import SwiftUI
import WidgetKit

/// 桌面小组件的数据源：只读 App Group 里的缓存，不发网络请求。
struct UyouEntry: TimelineEntry {
    let date: Date
    let storage: String
    let ratio: Double
    let title: String
    let subtitle: String
    let active: Bool
}

struct UyouProvider: TimelineProvider {
    func placeholder(in context: Context) -> UyouEntry {
        UyouEntry(
            date: Date(),
            storage: "10.01T / 10.01T",
            ratio: 0.62,
            title: "实时显示已开启",
            subtitle: "上传 / 下载进度会显示在这里",
            active: false
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (UyouEntry) -> Void) {
        completion(read())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UyouEntry>) -> Void) {
        let entry = read()
        // App 侧每次变化都会主动 reload，这里再兜一个 15 分钟的保底刷新。
        let next = Date().addingTimeInterval(15 * 60)
        completion(Timeline(entries: [entry], policy: .after(next)))
    }

    private func read() -> UyouEntry {
        let defaults = UyouShared.defaults
        let storage = defaults?.string(forKey: UyouShared.storageTextKey) ?? ""
        let ratio = defaults?.double(forKey: UyouShared.ratioKey) ?? 0
        let active = defaults?.bool(forKey: UyouShared.hasTransferKey) ?? false
        let title = defaults?.string(forKey: UyouShared.transferTitleKey) ?? ""
        let subtitle = defaults?.string(forKey: UyouShared.transferSubKey) ?? ""
        return UyouEntry(
            date: Date(),
            storage: storage.isEmpty ? "打开 App 同步容量" : storage,
            ratio: min(max(ratio, 0), 1),
            title: active && !title.isEmpty ? title : "实时显示已开启",
            subtitle: active && !subtitle.isEmpty ? subtitle : (storage.isEmpty ? "点一下打开蓝奏云优享" : "上传 / 下载进度会显示在这里"),
            active: active
        )
    }
}

struct UyouHomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "UyouHomeWidget", provider: UyouProvider()) { entry in
            UyouWidgetView(entry: entry)
                .containerBackground(for: .widget) {
                    LinearGradient(
                        colors: [Color(red: 0.16, green: 0.23, blue: 0.42), Color(red: 0.10, green: 0.13, blue: 0.24)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
        }
        .configurationDisplayName("蓝奏云优享")
        .description("显示优享会员容量与传输进度。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct UyouWidgetView: View {
    let entry: UyouEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "cloud.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 18, height: 18)
                Text("蓝奏云优享")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
                if entry.active {
                    Text("进行中")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color(red: 0.61, green: 0.82, blue: 1.0))
                }
            }

            Text(entry.storage)
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.7)
                .lineLimit(1)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.18))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Color(red: 0.31, green: 0.70, blue: 1.0), Color(red: 0.56, green: 0.48, blue: 1.0)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(4, geo.size.width * entry.ratio))
                }
            }
            .frame(height: 4)

            Text(entry.title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.white.opacity(0.94))
                .lineLimit(1)
            Text(entry.subtitle)
                .font(.system(size: 10))
                .foregroundStyle(.white.opacity(0.7))
                .lineLimit(1)

            Spacer(minLength: 0)
        }
        .padding(14)
    }
}
