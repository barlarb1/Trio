import SwiftUI
import WidgetKit

@main struct LiveActivityBundle: WidgetBundle {
    var body: some Widget {
        LiveActivity()
        LockScreenReadingsWidget()
        LockScreenRangeWidget()
        LockScreenTrendWidget()
        LockScreenMiniWidget()
        LockScreenInsulinWidget()
        #if canImport(AlarmKit)
            if #available(iOS 26.0, *) {
                MealTimeReminderWidget()
            }
        #endif
    }
}
