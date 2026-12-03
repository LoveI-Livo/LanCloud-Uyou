import Foundation

#if canImport(ActivityKit)
import ActivityKit

/// 实时活动的数据结构：App 与小组件扩展共用这一份，字段必须完全一致，
/// 否则系统会拒绝更新（ActivityKit 按 Codable 结构匹配）。
@available(iOS 16.1, *)
public struct UyouActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        /// 任务名（文件名）。
        public var title: String
        /// 「上传中 · 12.3M / 80M · 35%」这类副标题。
        public var subtitle: String
        /// 0...1
        public var progress: Double
        /// true = 上传，false = 下载。
        public var isUpload: Bool

        public init(title: String, subtitle: String, progress: Double, isUpload: Bool) {
            self.title = title
            self.subtitle = subtitle
            self.progress = progress
            self.isUpload = isUpload
        }
    }

    /// 活动开始时间，用来算「已用时」。
    public var startedAt: Date

    public init(startedAt: Date = Date()) {
        self.startedAt = startedAt
    }
}
#endif

/// App 与小组件共享的常量。
enum UyouShared {
    /// 主 App 与小组件共用的 App Group。
    static let appGroup = "group.com.lancloud.lancloud"

    static let storageTextKey = "widget.storageText"
    static let ratioKey = "widget.usedRatio"
    static let transferTitleKey = "widget.transferTitle"
    static let transferSubKey = "widget.transferSub"
    static let hasTransferKey = "widget.hasTransfer"

    static var defaults: UserDefaults? {
        UserDefaults(suiteName: appGroup)
    }
}
