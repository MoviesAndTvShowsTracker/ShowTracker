import SwiftUI
import WidgetKit

@main
struct MarqueeWidgetsBundle: WidgetBundle {
    var body: some Widget {
        UpNextWidget()
        ThisWeekWidget()
        StreakWidget()
    }
}
