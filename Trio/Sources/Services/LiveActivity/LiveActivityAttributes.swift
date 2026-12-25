import ActivityKit
import Foundation

struct LiveActivityAttributes: ActivityAttributes {
    enum LiveActivityItem: String, Hashable, Codable, Equatable {
        case currentGlucoseLarge
        case currentGlucoseLargeUncolored
        case currentGlucose
        case currentGlucoseColored
        case currentGlucoseWide
        case currentGlucoseWideUncolored
        case iob
        case cob
        case updatedLabel
        case totalDailyDose
        case empty
        case wideContinuation

        static let defaultItems: [Self] = [.currentGlucoseLarge, .iob, .cob, .updatedLabel]
    }

    struct SimpleViewStyle: Codable, Hashable {
        let fontSize: LiveActivityFontSize

        static let `default` = SimpleViewStyle(fontSize: .large)
    }

    struct ContentState: Codable, Hashable {
        let unit: String
        let bg: String
        /// Latest glucose reading in mg/dL; nil when no reading is shown.
        let glucose: Decimal?
        let direction: String?
        let change: String
        let date: Date?
        let highGlucose: Decimal
        let lowGlucose: Decimal
        let target: Decimal
        let glucoseColorScheme: String
        let useDetailedViewIOS: Bool
        let useDetailedViewWatchOS: Bool
        let simpleViewStyle: SimpleViewStyle
        let detailedViewState: ContentAdditionalState

        /// true for the first state that is set on the activity
        let isInitialState: Bool
    }

    struct ContentAdditionalState: Codable, Hashable {
        let chart: [ChartItem]
        let rotationDegrees: Double
        let cob: Decimal
        let iob: Decimal
        let tdd: Decimal
        let isOverrideActive: Bool
        let overrideName: String
        let overrideDate: Date
        let overrideDuration: Decimal
        let overrideTarget: Decimal
        let isTempTargetActive: Bool
        let tempTargetName: String
        let tempTargetDate: Date
        let tempTargetDuration: Decimal
        let tempTargetTarget: Decimal
        let widgetItems: [LiveActivityItem]
        let minForecast: [Int]
        let maxForecast: [Int]
        let forecastLines: [ForecastLine]
        let forecastDisplayType: String
        /// Insulin on board in hundredths of a unit, one value every 5 minutes, latest first.
        var iobHistory: [Int]?
        /// Projected insulin on board in hundredths of a unit, one value every 5 minutes, starting 5 minutes from now.
        var iobForecast: [Int]?
    }

    struct ChartItem: Codable, Hashable {
        let value: Decimal
        let date: Date

        init(value: Decimal, date: Date) {
            self.value = value
            // Whole seconds, so that a decoded item equals the original.
            self.date = Date(timeIntervalSinceReferenceDate: date.timeIntervalSinceReferenceDate.rounded())
        }

        // A Live Activity may hold 4 KB in total, and six hours of readings take most of it.
        // Short keys and whole numbers make room for the insulin values.
        private enum CodingKeys: String, CodingKey {
            case value = "v"
            case date = "d"
        }

        /// Keys used up to build 11, so that an activity started before the update can still be read.
        private enum LegacyCodingKeys: String, CodingKey {
            case value
            case date
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if let value = try container.decodeIfPresent(Decimal.self, forKey: .value) {
                let seconds = try container.decode(Int.self, forKey: .date)
                self.init(value: value, date: Date(timeIntervalSinceReferenceDate: Double(seconds)))
            } else {
                let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)
                self.init(
                    value: try legacy.decode(Decimal.self, forKey: .value),
                    date: try legacy.decode(Date.self, forKey: .date)
                )
            }
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(value, forKey: .value)
            try container.encode(Int(date.timeIntervalSinceReferenceDate), forKey: .date)
        }
    }

    struct ForecastLine: Codable, Hashable {
        let type: String
        let values: [Int]
    }

    let startDate: Date
}
