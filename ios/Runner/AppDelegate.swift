import AVFoundation
import Flutter
import PhotosUI
import UIKit
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// 正在等待结果的拍照请求（同一时间只允许一个）。
  private var pendingPhotoResult: FlutterResult?

  /// 正在等待结果的相册选取请求（同一时间只允许一个）。
  private var pendingMediaResult: FlutterResult?
  private var mediaPickerKind = "image"

  /// 当前正在展示的相册选择器。用户取消后系统关闭是异步的，如果这时用户
  /// 立刻再点一次「上传照片」，上一次的控制器可能还挂在屏幕上，直接 present
  /// 会抛「already presenting」，相册就再也打不开了。这里留个引用用来清理。
  private weak var activeMediaPicker: PHPickerViewController?

  /// present 看门狗：相册如果没能真正上屏，就在 1.2 秒后把请求收尾，
  /// 免得 Dart 侧一直等、后续每次点击都被「上一次选择还没结束」挡回来。
  private var mediaPresentWatchdog: DispatchWorkItem?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // 相机拍照通道。
    //
    // Dart 侧的 ProviderFilePicker.takePhoto() 原本只认 Android 的
    // ACTION_IMAGE_CAPTURE；iOS 上没有这条原生通道，点「拍一张」直接抛
    // no_camera，相机功能等于不存在。这里用系统相机控制器把这条路补上，
    // 拍完把图片写进临时目录并把路径返回给 Dart。
    guard
      let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "LanCloudCamera")
    else { return }
    let channel = FlutterMethodChannel(
      name: "lancloud/file_picker",
      binaryMessenger: registrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(FlutterError(code: "no_camera", message: "相机不可用", details: nil))
        return
      }
      switch call.method {
      case "takePhoto":
        self.takePhoto(result: result)
      case "pickMedia":
        self.pickMedia(arguments: call.arguments, result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: - 拍照

  private func takePhoto(result: @escaping FlutterResult) {
    guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
      result(FlutterError(code: "no_camera", message: "没有可用的相机", details: nil))
      return
    }
    guard pendingPhotoResult == nil else {
      result(FlutterError(code: "busy", message: "上一次拍照还没结束", details: nil))
      return
    }
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized:
      pendingPhotoResult = result
      presentCamera()
    case .notDetermined:
      // 首次使用：先要权限，授权后再弹相机。
      pendingPhotoResult = result
      AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
        DispatchQueue.main.async {
          guard let self = self else { return }
          if granted {
            self.presentCamera()
          } else {
            self.finishWithError("camera_denied", "相机权限被拒绝")
          }
        }
      }
    case .denied, .restricted:
      result(FlutterError(code: "camera_denied", message: "相机权限被拒绝", details: nil))
    @unknown default:
      result(FlutterError(code: "no_camera", message: "相机不可用", details: nil))
    }
  }

  private func presentCamera() {
    let picker = UIImagePickerController()
    picker.sourceType = .camera
    picker.allowsEditing = false
    picker.delegate = self

    guard let root = Self.topViewController() else {
      finishWithError("no_camera", "没有可用的相机")
      return
    }
    root.present(picker, animated: true)
  }

  // MARK: - 相册选取（照片 / 视频）

  /// 打开系统相册（PHPicker）选择照片或视频。
  ///
  /// 蓝奏云的上传白名单只认 jpg / png / mp4 这类扩展名，相册里直接拿到的
  /// HEIC / MOV 会被服务端挡掉，所以这里统一归一格式：照片按 JPEG 重写，
  /// 视频导出成 MP4，返回给 Dart 的已经是能直接上传的文件。
  private func pickMedia(arguments: Any?, result: @escaping FlutterResult) {
    let args = arguments as? [String: Any]
    let kind = (args?["type"] as? String) == "video" ? "video" : "image"
    let multiple = (args?["multiple"] as? Bool) ?? true

    // 上一次请求如果还挂着（用户取消后原生回调没回来，或者 present 没成功），
    // 先把它当「没选」结束掉，再把残留的相册控制器关掉。
    // 这里绝不能直接回 busy：那会变成「取消一次，相册就再也打不开」。
    settleStaleMediaRequest()

    var configuration = PHPickerConfiguration()
    configuration.filter = kind == "video" ? .videos : .images
    configuration.selectionLimit = multiple ? 0 : 1
    configuration.preferredAssetRepresentationMode = .compatible
    let picker = PHPickerViewController(configuration: configuration)
    picker.delegate = self

    pendingMediaResult = result
    mediaPickerKind = kind
    activeMediaPicker = picker

    presentMediaPicker(picker, attempt: 0)
  }

  /// 把上一次没来得及收尾的相册请求结束掉（按「没选」回给 Dart）。
  private func settleStaleMediaRequest() {
    mediaPresentWatchdog?.cancel()
    mediaPresentWatchdog = nil

    // 上一次的相册如果还在屏幕上，让它自己收（用户取消时系统本来就会关）。
    // 这里只把等待中的请求结束掉，绝不等 dismiss 的 completion：
    // 对一个「已经在关闭」的控制器再 dismiss，completion 可能永远不回来，
    // 新相册就一直没法 present —— 表现就是第二次点不开。
    if let stale = activeMediaPicker {
      activeMediaPicker = nil
      if stale.presentingViewController != nil {
        stale.dismiss(animated: false)
      }
    }

    let pending = pendingMediaResult
    pendingMediaResult = nil
    // 按「没选」回给 Dart：空列表，Dart 侧当作取消，不弹错误。
    pending?([[String: String]]())
  }

  /// 等顶层控制器真正空出来再弹相册。
  ///
  /// 相册关闭是异步的，用户取消后马上再点一次时，上一次的控制器可能还在
  /// 屏幕上（或者还在转场），这时候 present 会失败，表现为「相册打不开」。
  private func presentMediaPicker(_ picker: PHPickerViewController, attempt: Int) {
    guard pendingMediaResult != nil, activeMediaPicker === picker else { return }
    // 最多等 ~3 秒（30 × 0.1s），足够上一次相册的关闭动画走完。
    guard attempt < 30 else {
      finishMediaError("present_failed", "相册没能打开")
      return
    }
    guard let host = Self.topViewController() else {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
        self?.presentMediaPicker(picker, attempt: attempt + 1)
      }
      return
    }
    // 旧相册还没关干净 / 正卡在转场：等它自己消失，别去 dismiss 它。
    if host is PHPickerViewController || host.presentedViewController != nil
      || host.transitionCoordinator != nil
    {
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
        self?.presentMediaPicker(picker, attempt: attempt + 1)
      }
      return
    }
    host.present(picker, animated: true)
    startMediaPresentWatchdog(for: picker)
  }

  /// 相册没真正上屏（被别的转场吃掉、present 失败）时，1.2 秒后收尾，
  /// 否则 Dart 侧会永远等在这里，后面每次点击都不会有反应。
  private func startMediaPresentWatchdog(for picker: PHPickerViewController) {
    mediaPresentWatchdog?.cancel()
    let work = DispatchWorkItem { [weak self, weak picker] in
      guard let self = self, let picker = picker else { return }
      guard self.activeMediaPicker === picker, self.pendingMediaResult != nil else { return }
      let onScreen = picker.isViewLoaded && picker.view.window != nil
      guard !onScreen else { return }
      self.activeMediaPicker = nil
      self.finishMediaError("present_failed", "相册没能打开")
    }
    mediaPresentWatchdog = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 3.4, execute: work)
  }

  private func finishMedia(_ items: [[String: String]]) {
    mediaPresentWatchdog?.cancel()
    mediaPresentWatchdog = nil
    activeMediaPicker = nil
    let result = pendingMediaResult
    pendingMediaResult = nil
    result?(items)
  }

  private func finishMediaError(_ code: String, _ message: String) {
    mediaPresentWatchdog?.cancel()
    mediaPresentWatchdog = nil
    activeMediaPicker = nil
    let result = pendingMediaResult
    pendingMediaResult = nil
    result?(FlutterError(code: code, message: message, details: nil))
  }

  /// 逐个处理选中的媒体（串行，避免多个视频同时转码），全部结束后一次性回传。
  private func process(
    _ results: [PHPickerResult],
    index: Int,
    kind: String,
    collected: [[String: String]],
    completion: @escaping ([[String: String]]) -> Void
  ) {
    guard index < results.count else {
      completion(collected)
      return
    }
    let item = results[index]
    let done: ([String: String]?) -> Void = { [weak self] entry in
      guard let self = self else { return }
      var next = collected
      if let entry = entry { next.append(entry) }
      self.process(
        results,
        index: index + 1,
        kind: kind,
        collected: next,
        completion: completion
      )
    }
    if kind == "video" {
      exportVideo(item, index: index, completion: done)
    } else {
      exportImage(item, index: index, completion: done)
    }
  }

  /// 照片：解码后统一写 JPEG（HEIC / PNG 都能覆盖）。
  private func exportImage(
    _ item: PHPickerResult,
    index: Int,
    completion: @escaping ([String: String]?) -> Void
  ) {
    item.itemProvider.loadFileRepresentation(
      forTypeIdentifier: Self.registeredType(
        of: item.itemProvider,
        conformingTo: .image
      )
    ) { url, _ in
      guard
        let url = url,
        let data = try? Data(contentsOf: url),
        let image = UIImage(data: data),
        let jpeg = image.jpegData(compressionQuality: 0.9)
      else {
        completion(nil)
        return
      }
      do {
        let target = try Self.mediaDirectory().appendingPathComponent(
          Self.mediaName(prefix: "photo", index: index, ext: "jpg")
        )
        try jpeg.write(to: target)
        completion(["path": target.path, "name": target.lastPathComponent])
      } catch {
        completion(nil)
      }
    }
  }

  /// 视频：先拷到临时目录（系统给的 url 在回调结束后失效），再导出 MP4。
  private func exportVideo(
    _ item: PHPickerResult,
    index: Int,
    completion: @escaping ([String: String]?) -> Void
  ) {
    item.itemProvider.loadFileRepresentation(
      forTypeIdentifier: Self.registeredType(
        of: item.itemProvider,
        conformingTo: .movie
      )
    ) { url, _ in
      guard let url = url else {
        completion(nil)
        return
      }
      do {
        let dir = try Self.mediaDirectory()
        let ext = url.pathExtension.isEmpty ? "mov" : url.pathExtension
        let source = dir.appendingPathComponent(
          Self.mediaName(prefix: "src", index: index, ext: ext)
        )
        try? FileManager.default.removeItem(at: source)
        try FileManager.default.copyItem(at: url, to: source)
        let target = dir.appendingPathComponent(
          Self.mediaName(prefix: "video", index: index, ext: "mp4")
        )
        try? FileManager.default.removeItem(at: target)

        let asset = AVURLAsset(url: source)
        // 优先无损封装成 MP4；源文件编码不被 MP4 支持时退回中等质量重编码。
        var exporter = AVAssetExportSession(
          asset: asset,
          presetName: AVAssetExportPresetPassthrough
        )
        if exporter == nil || !(exporter?.supportedFileTypes.contains(.mp4) ?? false) {
          exporter = AVAssetExportSession(
            asset: asset,
            presetName: AVAssetExportPresetMediumQuality
          )
        }
        guard let session = exporter else {
          try? FileManager.default.removeItem(at: source)
          completion(nil)
          return
        }
        session.outputURL = target
        session.outputFileType = .mp4
        session.shouldOptimizeForNetworkUse = true
        session.exportAsynchronously {
          try? FileManager.default.removeItem(at: source)
          if session.status == .completed {
            completion(["path": target.path, "name": target.lastPathComponent])
          } else {
            try? FileManager.default.removeItem(at: target)
            completion(nil)
          }
        }
      } catch {
        completion(nil)
      }
    }
  }

  /// 取一个实际注册过的具体类型标识（`public.image` 这类抽象类型不一定能
  /// 直接取到文件；相册里的 HEIC / JPEG 会各自注册具体标识）。
  private static func registeredType(
    of provider: NSItemProvider,
    conformingTo type: UTType
  ) -> String {
    provider.registeredTypeIdentifiers.first { identifier in
      guard let candidate = UTType(identifier) else { return false }
      return candidate.conforms(to: type)
    } ?? type.identifier
  }

  private static func mediaDirectory() throws -> URL {
    let dir = FileManager.default.temporaryDirectory
      .appendingPathComponent("lancloud-media", isDirectory: true)
    try FileManager.default.createDirectory(
      at: dir,
      withIntermediateDirectories: true
    )
    return dir
  }

  private static func mediaName(
    prefix: String,
    index: Int,
    ext: String
  ) -> String {
    "\(prefix)-\(Int(Date().timeIntervalSince1970 * 1000))-\(index).\(ext)"
  }

  /// 当前最顶层的控制器（可能已经有弹窗盖着，要一路找到最上面）。
  private static func topViewController() -> UIViewController? {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
    // 前台可能同时有多个窗口（键盘、系统弹窗），只取普通层级的那个。
    let window =
      windows.first { $0.isKeyWindow && $0.windowLevel == .normal }
      ?? windows.first { $0.isKeyWindow }
      ?? windows.first { $0.windowLevel == .normal && !$0.isHidden }
    guard var top = window?.rootViewController else { return nil }
    while let presented = top.presentedViewController {
      top = presented
    }
    return top
  }

  private func finishWithPath(_ path: String?) {
    let result = pendingPhotoResult
    pendingPhotoResult = nil
    result?(path)
  }

  private func finishWithError(_ code: String, _ message: String) {
    let result = pendingPhotoResult
    pendingPhotoResult = nil
    result?(FlutterError(code: code, message: message, details: nil))
  }
}

extension AppDelegate: UIImagePickerControllerDelegate, UINavigationControllerDelegate {
  func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
    picker.dismiss(animated: true) { [weak self] in
      // 用户取消：返回 null，Dart 侧按「没选」处理，不弹错误。
      self?.finishWithPath(nil)
    }
  }

  func imagePickerController(
    _ picker: UIImagePickerController,
    didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
  ) {
    let image =
      (info[.originalImage] as? UIImage)
      ?? (info[.editedImage] as? UIImage)
    picker.dismiss(animated: true) { [weak self] in
      guard let self = self else { return }
      guard let image = image, let data = image.jpegData(compressionQuality: 0.92) else {
        self.finishWithError("encode_failed", "照片处理失败")
        return
      }
      let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("lancloud-camera", isDirectory: true)
      do {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = "scan-\(Int(Date().timeIntervalSince1970 * 1000)).jpg"
        let url = dir.appendingPathComponent(name)
        try data.write(to: url)
        self.finishWithPath(url.path)
      } catch {
        self.finishWithError("write_failed", "照片保存失败")
      }
    }
  }
}

extension AppDelegate: PHPickerViewControllerDelegate {
  func picker(
    _ picker: PHPickerViewController,
    didFinishPicking results: [PHPickerResult]
  ) {
    mediaPresentWatchdog?.cancel()
    mediaPresentWatchdog = nil
    if activeMediaPicker === picker {
      activeMediaPicker = nil
    }

    guard pendingMediaResult != nil else {
      // 已经没有等待中的请求（这次是上一次残留的控制器回来的），只管关掉。
      if picker.presentingViewController != nil {
        picker.dismiss(animated: false)
      }
      return
    }

    guard !results.isEmpty else {
      // 用户取消：系统自己会把相册关掉，这里立刻回「没选」，不再等
      // dismiss 的 completion（那个 completion 经常不回来，会把下一次
      // 打开相册的请求拖死，也就是「取消一次后再也打不开」）。
      if picker.presentingViewController != nil {
        picker.dismiss(animated: true)
      }
      finishMedia([])
      return
    }

    let kind = mediaPickerKind
    // 先关掉相册再处理文件：转码可能要几秒，不能让相册一直挡在前面。
    picker.dismiss(animated: true)
    process(results, index: 0, kind: kind, collected: []) { [weak self] items in
      DispatchQueue.main.async { self?.finishMedia(items) }
    }
  }
}
