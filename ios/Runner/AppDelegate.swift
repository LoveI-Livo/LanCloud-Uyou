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

    // 桌面小组件 / 实时活动：只有跑过 tool/ios/add_widget_target.rb 之后
    // （编译条件里带上 UYOU_WIDGET）才会编译进来，默认不影响 iOS 构建。
    #if UYOU_WIDGET
    if let widgetRegistrar = engineBridge.pluginRegistry.registrar(forPlugin: "LanCloudUyouWidget") {
      UyouBridge.register(messenger: widgetRegistrar.messenger())
    }
    #endif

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
      case "compressVideo":
        self.compressVideo(arguments: call.arguments, result: result)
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

  // MARK: - 视频压缩（超过单文件上限时自动压到上限以内）

  /// 把视频逐级降预设导出 MP4，取第一个小于目标体积的结果。
  ///
  /// 全程只产出一个文件（不切片、不拆分），压不到目标时返回 nil，
  /// 由 Dart 侧给出「压缩后仍然超限」的提示。
  private func compressVideo(arguments: Any?, result: @escaping FlutterResult) {
    guard
      let args = arguments as? [String: Any],
      let path = args["path"] as? String,
      FileManager.default.fileExists(atPath: path)
    else {
      result(FlutterError(code: "no_source", message: "视频文件不存在", details: nil))
      return
    }
    let target =
      (args["targetBytes"] as? NSNumber)?.int64Value ?? (100 * 1024 * 1024)
    let output =
      (args["outputPath"] as? String)
      ?? (NSTemporaryDirectory() + "lancloud-compress-\(UUID().uuidString).mp4")
    let presets = [
      AVAssetExportPreset1920x1080,
      AVAssetExportPreset1280x720,
      AVAssetExportPreset960x540,
      AVAssetExportPreset640x480,
      AVAssetExportPresetLowQuality,
    ]
    let asset = AVURLAsset(url: URL(fileURLWithPath: path))
    exportVideo(
      asset: asset,
      presets: presets,
      index: 0,
      output: output,
      target: target,
      result: result
    )
  }

  private func exportVideo(
    asset: AVURLAsset,
    presets: [String],
    index: Int,
    output: String,
    target: Int64,
    result: @escaping FlutterResult
  ) {
    guard index < presets.count else {
      // 全部预设都压不到目标：回 nil，交给 Dart 侧报「无法压缩到限制以内」。
      result(nil)
      return
    }
    try? FileManager.default.removeItem(atPath: output)
    guard let session = AVAssetExportSession(
      asset: asset,
      presetName: presets[index]
    ) else {
      exportVideo(
        asset: asset,
        presets: presets,
        index: index + 1,
        output: output,
        target: target,
        result: result
      )
      return
    }
    let tmp = output + ".\(index).tmp.mp4"
    try? FileManager.default.removeItem(atPath: tmp)
    session.outputURL = URL(fileURLWithPath: tmp)
    session.outputFileType = .mp4
    session.shouldOptimizeForNetworkUse = true
    // 让系统按目标体积自己控码率：同一档位下尽量保住画质，
    // 不会出现「降到最低档还是超过 100MB」的情况。
    session.fileLengthLimit = target

    guard session.supportedFileTypes.contains(.mp4) else {
      exportVideo(
        asset: asset,
        presets: presets,
        index: index + 1,
        output: output,
        target: target,
        result: result
      )
      return
    }

    session.exportAsynchronously { [weak self] in
      DispatchQueue.main.async {
        guard let self = self else { return }
        let attributes = try? FileManager.default.attributesOfItem(atPath: tmp)
        let size = (attributes?[.size] as? NSNumber)?.int64Value ?? Int64.max
        if session.status == .completed, size < target {
          try? FileManager.default.removeItem(atPath: output)
          try? FileManager.default.moveItem(atPath: tmp, toPath: output)
          result(["path": output, "size": size])
          return
        }
        try? FileManager.default.removeItem(atPath: tmp)
        self.exportVideo(
          asset: asset,
          presets: presets,
          index: index + 1,
          output: output,
          target: target,
          result: result
        )
      }
    }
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

    // 上一次请求无论处于什么状态，先按「没选」结束掉。
    // 关键：Dart 侧的 await 必须有确定的结果，否则「上一次」永远挂着，
    // 界面表现为取消一次相册之后就再也点不开（只能退页重进）。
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

  /// 把选中的结果回给 Dart，并把这次请求彻底清干净。
  private func finishMedia(_ items: [[String: String]]) {
    mediaPresentWatchdog?.cancel()
    mediaPresentWatchdog = nil
    let pending = pendingMediaResult
    pendingMediaResult = nil
    if let picker = activeMediaPicker {
      activeMediaPicker = nil
      if picker.presentingViewController != nil {
        picker.dismiss(animated: false)
      }
    }
    pending?(items)
  }

  /// 相册打不开时回一个可识别的错误码，Dart 侧重试或提示。
  private func finishMediaError(_ code: String, _ message: String) {
    mediaPresentWatchdog?.cancel()
    mediaPresentWatchdog = nil
    let pending = pendingMediaResult
    pendingMediaResult = nil
    if let picker = activeMediaPicker {
      activeMediaPicker = nil
      if picker.presentingViewController != nil {
        picker.dismiss(animated: false)
      }
    }
    pending?(FlutterError(code: code, message: message, details: nil))
  }

  /// 把上一次没来得及收尾的相册请求结束掉（按「没选」回给 Dart）。
  private func settleStaleMediaRequest() {
    mediaPresentWatchdog?.cancel()
    mediaPresentWatchdog = nil

    if let stale = activeMediaPicker {
      activeMediaPicker = nil
      if stale.presentingViewController != nil {
        stale.dismiss(animated: false)
      }
    }

    let pending = pendingMediaResult
    pendingMediaResult = nil
    // 空列表 = 用户没选，Dart 侧不弹任何错误。
    pending?([[String: String]]())
  }

  /// 从根控制器弹相册。
  ///
  /// 之前是在「最顶层控制器」上 present，取消后 UIKit 的关闭动画还没走完时，
  /// 最顶层取到的正好是那个正在消失的相册，新的相册就永远弹不出来。这里改成
  /// 固定从根控制器弹：根上只要还有东西盖着（上一次的相册正在关闭），就先等
  /// 它彻底消失再弹；最多等 3 秒，等不到就把请求收尾，绝不把 Dart 挂死。
  private func presentMediaPicker(_ picker: PHPickerViewController, attempt: Int) {
    DispatchQueue.main.async { [weak self] in
      guard let self = self,
            self.pendingMediaResult != nil,
            self.activeMediaPicker === picker
      else { return }
      guard let host = Self.rootViewController() else {
        self.finishMediaError("no_picker", "相册不可用")
        return
      }
      if let presented = host.presentedViewController {
        if attempt >= 30 {
          self.activeMediaPicker = nil
          self.finishMediaError("present_failed", "相册没能打开")
          return
        }
        if !presented.isBeingDismissed {
          presented.dismiss(animated: false)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
          self?.presentMediaPicker(picker, attempt: attempt + 1)
        }
        return
      }
      host.present(picker, animated: true)
      // 相册没有真正上屏（被别的转场吃掉）时收尾，避免 Dart 侧永久等待。
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
        guard let self = self,
              self.pendingMediaResult != nil,
              self.activeMediaPicker === picker
        else { return }
        if picker.view.window == nil {
          self.activeMediaPicker = nil
          self.finishMediaError("present_failed", "相册没能打开")
        }
      }
    }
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

  /// 前台 KeyWindow 的根控制器：相册固定从这里弹，保证每次都能弹出来。
  private static func rootViewController() -> UIViewController? {
    let windows = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
    let window =
      windows.first { $0.isKeyWindow && $0.windowLevel == .normal }
      ?? windows.first { $0.isKeyWindow }
      ?? windows.first { $0.windowLevel == .normal && !$0.isHidden }
    return window?.rootViewController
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
      // 用户取消：先立刻把结果回给 Dart（不能等关闭动画，等就可能在动画
      // 没走完时被下一次请求撞上），再从根控制器上关掉相册。下一次点开
      // 时 presentMediaPicker 会自己等这个控制器彻底消失。
      // finishMedia 内部会把相册关掉并结束这次请求。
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
