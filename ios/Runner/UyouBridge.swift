import Flutter
import WidgetKit

#if canImport(ActivityKit)
import ActivityKit
#endif

/// 桌面小组件 + 实时活动的 Dart 桥。
///
/// 和 Android 用同一个通道名，Dart 侧不用分平台写两套调用；方法不存在时
/// （老系统 / 未开启实时活动）静默返回，不影响任何页面。
enum UyouBridge {
    /// 用 Any 存，避免把 ActivityKit 的类型带进 iOS 15 的编译单元。
    private static var activity: Any?

    static func register(messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(name: "lancloud/uyou_widget", binaryMessenger: messenger)
        channel.setMethodCallHandler { call, result in
            switch call.method {
            case "update":
                let args = call.arguments as? [String: Any] ?? [:]
                writeWidget(args)
                result(true)
            case "clear":
                writeWidget([:])
                endActivity()
                result(true)
            case "liveUpdate":
                let args = call.arguments as? [String: Any] ?? [:]
                updateActivity(args)
                result(true)
            case "liveEnd":
                endActivity()
                result(true)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
    }

    // MARK: - 桌面小组件

    private static func writeWidget(_ args: [String: Any]) {
        guard let defaults = UyouShared.defaults else { return }
        defaults.set(args["storageText"] as? String ?? "", forKey: UyouShared.storageTextKey)
        defaults.set(args["usedRatio"] as? Double ?? 0, forKey: UyouShared.ratioKey)
        defaults.set(args["transferTitle"] as? String ?? "", forKey: UyouShared.transferTitleKey)
        defaults.set(args["transferSub"] as? String ?? "", forKey: UyouShared.transferSubKey)
        defaults.set(args["hasTransfer"] as? Bool ?? false, forKey: UyouShared.hasTransferKey)
        if #available(iOS 14.0, *) {
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: - 实时活动

    private static func updateActivity(_ args: [String: Any]) {
        guard #available(iOS 16.2, *) else { return }
        let title = args["transferTitle"] as? String ?? ""
        let subtitle = args["transferSub"] as? String ?? ""
        let progress = args["usedRatio"] as? Double ?? 0
        let isUpload = args["isUpload"] as? Bool ?? false
        if title.isEmpty { return }
        let state = UyouActivityAttributes.ContentState(
            title: title,
            subtitle: subtitle,
            progress: min(max(progress, 0), 1),
            isUpload: isUpload
        )
        if let current = activity as? Activity<UyouActivityAttributes> {
            Task {
                await current.update(ActivityContent(state: state, staleDate: nil))
            }
        } else {
            do {
                activity = try Activity.request(
                    attributes: UyouActivityAttributes(),
                    content: ActivityContent(state: state, staleDate: nil),
                    pushType: nil
                )
            } catch {
                // 用户在系统设置里关掉了实时活动，或者当前设备不支持：忽略。
            }
        }
    }

    private static func endActivity() {
        guard #available(iOS 16.2, *) else { return }
        guard let current = activity as? Activity<UyouActivityAttributes> else { return }
        activity = nil
        Task {
            await current.end(nil, dismissalPolicy: .immediate)
        }
    }
}
