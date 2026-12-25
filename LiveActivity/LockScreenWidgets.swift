import SwiftUI
import WidgetKit

extension LockScreenEntry: TimelineEntry {}

struct LockScreenProvider: TimelineProvider {
    func placeholder(in _: Context) -> LockScreenEntry {
        LockScreenEntry(date: Date(), state: LockScreenWidgetStore.load())
    }

    func getSnapshot(in _: Context, completion: @escaping (LockScreenEntry) -> Void) {
        completion(LockScreenEntry(date: Date(), state: LockScreenWidgetStore.load()))
    }

    /// The app asks for a new timeline when a reading is worth one of the limited refreshes (LiveActivityManager).
    /// Until then, an entry every 5 minutes lets insulin run down and an old reading show its age.
    func getTimeline(in _: Context, completion: @escaping (Timeline<LockScreenEntry>) -> Void) {
        let state = LockScreenWidgetStore.load()
        let now = Date()
        let entries = (0 ... 24).map { LockScreenEntry(date: now.addingTimeInterval(Double($0) * 300), state: state) }
        completion(Timeline(entries: entries, policy: .atEnd))
    }
}

struct LockScreenReadingsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TrioLockScreenReadings", provider: LockScreenProvider()) { entry in
            LockScreenReadingsView(entry: entry).containerBackground(for: .widget) {}
        }
        .configurationDisplayName("Readings")
        .description("Glucose, forecast, insulin, carbs and a graph.")
        .supportedFamilies([.accessoryRectangular])
    }
}

struct LockScreenRangeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TrioLockScreenRange", provider: LockScreenProvider()) { entry in
            LockScreenRangeView(entry: entry).containerBackground(for: .widget) {}
        }
        .configurationDisplayName("Range")
        .description("Where your glucose is between low and high.")
        .supportedFamilies([.accessoryCircular])
    }
}

struct LockScreenTrendWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TrioLockScreenTrend", provider: LockScreenProvider()) { entry in
            LockScreenTrendView(entry: entry).containerBackground(for: .widget) {}
        }
        .configurationDisplayName("Trend")
        .description("Glucose, arrow and change.")
        .supportedFamilies([.accessoryCircular])
    }
}

struct LockScreenMiniWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TrioLockScreenMini", provider: LockScreenProvider()) { entry in
            LockScreenMiniView(entry: entry).containerBackground(for: .widget) {}
        }
        .configurationDisplayName("Mini")
        .description("Glucose with a short graph.")
        .supportedFamilies([.accessoryCircular])
    }
}

struct LockScreenInsulinWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TrioLockScreenInsulin", provider: LockScreenProvider()) { entry in
            LockScreenInsulinView(entry: entry).containerBackground(for: .widget) {}
        }
        .configurationDisplayName("Insulin")
        .description("Insulin on board, emptying as it is used up.")
        .supportedFamilies([.accessoryCircular])
    }
}
