import SwiftUI
import WidgetKit

@main
struct LanCloudWidgetBundle: WidgetBundle {
    @WidgetBundleBuilder
    var body: some Widget {
        UyouHomeWidget()
        UyouLiveActivityWidget()
    }
}
