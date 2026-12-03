import ActivityKit
import SwiftUI
import WidgetKit

/// 实时活动（锁屏 + 灵动岛）。
@available(iOS 16.1, *)
struct UyouLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: UyouActivityAttributes.self) { context in
            // 锁屏 / 通知中心
            HStack(alignment: .center, spacing: 12) {
                ZStack {
                    Circle()
                        .stroke(Color.white.opacity(0.18), lineWidth: 3)
                    Circle()
                        .trim(from: 0, to: max(0.02, context.state.progress))
                        .stroke(
                            context.state.isUpload
                                ? Color(red: 0.31, green: 0.70, blue: 1.0)
                                : Color(red: 0.19, green: 0.82, blue: 0.35),
                            style: StrokeStyle(lineWidth: 3, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                    Text("\(Int(context.state.progress * 100))")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(context.state.subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(context.state.isUpload ? "上传" : "下载")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.white.opacity(0.14)))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .activityBackgroundTint(Color(red: 0.10, green: 0.13, blue: 0.24))
            .activitySystemActionForegroundColor(.white)

        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        Text(context.state.isUpload ? "上传" : "下载")
                            .font(.system(size: 12, weight: .semibold))
                    } icon: {
                        Image(systemName: context.state.isUpload ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                    }
                    .foregroundStyle(context.state.isUpload ? Color(red: 0.31, green: 0.70, blue: 1.0) : Color(red: 0.19, green: 0.82, blue: 0.35))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text("\(Int(context.state.progress * 100))%")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        ProgressView(value: min(max(context.state.progress, 0), 1))
                            .tint(context.state.isUpload ? Color(red: 0.31, green: 0.70, blue: 1.0) : Color(red: 0.19, green: 0.82, blue: 0.35))
                        Text(context.state.subtitle)
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(1)
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.isUpload ? "arrow.up" : "arrow.down")
                    .foregroundStyle(.white)
            } compactTrailing: {
                Text("\(Int(context.state.progress * 100))%")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
            } minimal: {
                Image(systemName: context.state.isUpload ? "arrow.up" : "arrow.down")
                    .foregroundStyle(.white)
            }
            .keylineTint(context.state.isUpload ? Color(red: 0.31, green: 0.70, blue: 1.0) : Color(red: 0.19, green: 0.82, blue: 0.35))
        }
    }
}
