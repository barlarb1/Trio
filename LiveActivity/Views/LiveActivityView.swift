import ActivityKit
import Charts
import Foundation
import SwiftUI
import WidgetKit

struct LiveActivityView: View {
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.isWatchOS) var isWatchOS

    var context: ActivityViewContext<LiveActivityAttributes>

    private var hasStaticColorScheme: Bool {
        context.state.glucoseColorScheme == "staticColor"
    }

    private var glucoseColor: Color {
        context.state.glucoseColor
    }

    var body: some View {
        if isWatchOS, context.state.useDetailedViewWatchOS {
            VStack {
                HStack {
                    LiveActivityBGLabelWatchView(context: context, glucoseColor: glucoseColor)
                    Spacer()
                    LiveActivityIOBLabelWatchView(context: context, additionalState: context.state.detailedViewState)
                    Spacer()
                    LiveActivityUpdatedLabelView(context: context, isDetailedLayout: true)
                }
                LiveActivityChartView(context: context, additionalState: context.state.detailedViewState)
                    .frame(maxWidth: UIScreen.main.bounds.width * 0.9)
            }
            .addLiveActivityModifiers(isWatchOS: true)

        } else if isWatchOS {
            HStack {
                LiveActivityBGLabelLargeView(
                    context: context,
                    glucoseColor: glucoseColor
                )
                Spacer()
                VStack {
                    LiveActivityGlucoseDeltaLabelView(
                        context: context,
                        glucoseColor: .primary
                    )
                    LiveActivityUpdatedLabelView(context: context, isDetailedLayout: false)
                }
            }
            .addLiveActivityModifiers(isWatchOS: true)

        } else if context.state.useDetailedViewIOS {
            // Personal build: one-line lock screen strip.
            LiveActivityReadingsView(state: context.state, isStale: context.isStale)
                .privacySensitive()
                .activityBackgroundTint(Color.black.opacity(0.74))
                .activitySystemActionForegroundColor(Color.white)
        } else {
            let simpleViewStyle = context.state.simpleViewStyle

            Group {
                if context.state.isInitialState {
                    Text("Live Activity Expired. Open Trio to Refresh").minimumScaleFactor(0.01)
                } else {
                    HStack(spacing: 3) {
                        LiveActivityBGAndTrendView(context: context, size: .expanded, glucoseColor: glucoseColor)
                            .font(simpleViewStyle.glucoseFont)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 5) {
                            LiveActivityGlucoseDeltaLabelView(
                                context: context,
                                glucoseColor: hasStaticColorScheme ? .primary : glucoseColor
                            ).font(.title3)
                            LiveActivityUpdatedLabelView(context: context, isDetailedLayout: false)
                                .font(.caption)
                                .foregroundStyle(.primary.opacity(0.7))
                        }
                    }
                }
            }
            .addLiveActivityModifiers(isWatchOS: false, verticalPadding: simpleViewStyle.fontSize.verticalPadding)
        }
    }
}

// Expanded, minimal, compact view components
struct LiveActivityExpandedLeadingView: View {
    var context: ActivityViewContext<LiveActivityAttributes>
    var glucoseColor: Color

    var body: some View {
        LiveActivityBGAndTrendView(context: context, size: .expanded, glucoseColor: glucoseColor).font(.title2)
            .padding(.leading, 5)
    }
}

struct LiveActivityExpandedTrailingView: View {
    var context: ActivityViewContext<LiveActivityAttributes>
    var glucoseColor: Color

    var body: some View {
        LiveActivityGlucoseDeltaLabelView(context: context, glucoseColor: glucoseColor).font(.title2)
            .padding(.trailing, 5)
    }
}

struct LiveActivityExpandedBottomView: View {
    var context: ActivityViewContext<LiveActivityAttributes>

    var body: some View {
        if context.state.isInitialState {
            Text("Live Activity Expired. Open Trio to Refresh").minimumScaleFactor(0.01)
        } else if context.state.useDetailedViewIOS {
            LiveActivityChartView(context: context, additionalState: context.state.detailedViewState)
                .addIsWatchOS()
        }
    }
}

struct LiveActivityExpandedCenterView: View {
    var context: ActivityViewContext<LiveActivityAttributes>

    var body: some View {
        LiveActivityUpdatedLabelView(context: context, isDetailedLayout: false)
            .font(Font.caption)
            .foregroundStyle(Color.secondary)
            .addIsWatchOS()
    }
}

struct LiveActivityCompactLeadingView: View {
    var context: ActivityViewContext<LiveActivityAttributes>
    var glucoseColor: Color

    var body: some View {
        LiveActivityBGAndTrendView(context: context, size: .compact, glucoseColor: glucoseColor)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

struct LiveActivityCompactTrailingView: View {
    var context: ActivityViewContext<LiveActivityAttributes>
    var glucoseColor: Color

    var body: some View {
        LiveActivityGlucoseDeltaLabelView(context: context, glucoseColor: glucoseColor).padding(.trailing, 4)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }
}

struct LiveActivityMinimalView: View {
    var context: ActivityViewContext<LiveActivityAttributes>
    var glucoseColor: Color

    var body: some View {
        let (label, characterCount) = bgAndTrend(context: context, size: .minimal, glucoseColor: glucoseColor)
        let adjustedLabel = label.padding(.leading, 5).padding(.trailing, 2)

        if characterCount < 4 {
            adjustedLabel.fontWidth(.condensed)
        } else if characterCount < 5 {
            adjustedLabel.fontWidth(.compressed)
        } else {
            adjustedLabel.fontWidth(.compressed)
        }
    }
}

// MARK: - Personal build: lock screen strip ("Readings")

/// One line on the lock screen: glucose, trend, change and time, then one bar for every 5 minute reading,
/// the forecast in orange, and the insulin still acting hanging underneath in white.
///
/// iOS never draws a lock screen Live Activity shorter than 64 pt. Anything shorter is centred in an empty
/// 64 pt panel, so the strip is laid out to fill exactly that height.
struct LiveActivityReadingsView: View {
    static let height: CGFloat = 64

    var state: LiveActivityAttributes.ContentState
    var isStale: Bool

    /// White while in range. Close to or past a limit, it takes the colour of the reading.
    private var numberColor: Color {
        if isStale { return .white.opacity(0.45) }
        guard let glucose = state.glucose else { return .white }
        let isNearLow = glucose < state.lowGlucose + 9
        return isNearLow || glucose > state.highGlucose ? state.glucoseColor : .white
    }

    private var readingTime: String {
        guard let date = state.detailedViewState.chart.map(\.date).max() ?? state.date else { return "--" }
        return date.formatted(date: .omitted, time: .shortened)
    }

    /// Number of trend arrows to draw: two or three mean a fast rise or fall.
    private var arrowCount: Int {
        guard !isStale, let direction = state.direction else { return 0 }
        let arrows = direction.unicodeScalars.filter { ["↑", "↗", "→", "↘", "↓"].contains($0) }
        return min(arrows.count, 3)
    }

    private var iobText: String {
        let value = NSDecimalNumber(decimal: state.detailedViewState.iob).doubleValue
        return value.formatted(.number.precision(.fractionLength(1))) + " U"
    }

    var body: some View {
        GeometryReader { proxy in
            // The outer display is about 350 pt wide, the inner one about 457 pt.
            let isNarrow = proxy.size.width < 400

            HStack(spacing: isNarrow ? 8 : 12) {
                HStack(spacing: isNarrow ? 5 : 7) {
                    Text(state.bg)
                        .font(.system(size: isNarrow ? 28 : 34, weight: .semibold))
                        .tracking(-0.8)
                        .foregroundStyle(numberColor)

                    if arrowCount > 0 {
                        HStack(spacing: -2) {
                            ForEach(0 ..< arrowCount, id: \.self) { _ in
                                Image(systemName: "arrow.right")
                                    .font(.system(size: isNarrow ? 14 : 17, weight: .semibold))
                                    .rotationEffect(.degrees(state.detailedViewState.rotationDegrees))
                            }
                        }
                        .foregroundStyle(numberColor)
                    }

                    if isStale {
                        labels(top: "Last", bottom: readingTime, alignment: .leading, isNarrow: isNarrow)
                    } else {
                        labels(
                            top: state.change.isEmpty ? "--" : state.change,
                            bottom: readingTime,
                            alignment: .leading,
                            isNarrow: isNarrow
                        )
                    }
                }
                .fixedSize()

                LiveActivityReadingsChartView(state: state, isStale: isStale)
                    .frame(maxWidth: .infinity)

                labels(
                    top: iobText,
                    bottom: "\(state.detailedViewState.cob) g",
                    alignment: .trailing,
                    isNarrow: isNarrow
                )
                .fixedSize()
            }
            .padding(.leading, isNarrow ? 16 : 20)
            .padding(.trailing, isNarrow ? 16 : 20)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .monospacedDigit()
        .lineLimit(1)
        .dynamicTypeSize(.large)
        .frame(height: Self.height)
    }

    private func labels(top: String, bottom: String, alignment: HorizontalAlignment, isNarrow: Bool) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(top)
                .font(.system(size: isNarrow ? 13 : 15, weight: .medium))
                .foregroundStyle(Color.white)
            Text(bottom)
                .font(.system(size: isNarrow ? 12 : 13))
                .foregroundStyle(Color.white.opacity(0.62))
        }
    }
}

/// The bars. Everything is placed on a grid of 5 minute slots, with the latest reading at slot 0.
struct LiveActivityReadingsChartView: View {
    var state: LiveActivityAttributes.ContentState
    var isStale: Bool

    private struct Bar: Identifiable {
        let id: String
        let slot: Int
        let bottom: Double
        let top: Double
        let color: Color
    }

    private struct ForecastRange {
        let low: Double
        let high: Double
    }

    // Heights in points. Insulin hangs below, glucose stands above.
    private let chartHeight: Double = 46
    private let insulinTop: Double = 9.5
    private let glucoseBottom: Double = 12
    private let slotWidth: CGFloat = 4.2
    private let barWidth: CGFloat = 2.4

    var body: some View {
        GeometryReader { proxy in
            let slotCount = max(Int(proxy.size.width / slotWidth), 6)
            let forecast: [ForecastRange] = isStale ? [] : Array(forecastRange.prefix(slotCount / 3))
            let futureCount = isStale ? slotCount / 3 : forecast.count
            let pastCount = slotCount - futureCount - 1
            let bars = makeBars(pastCount: pastCount, forecast: forecast)

            Chart(bars) { bar in
                BarMark(
                    x: .value("Time", Double(bar.slot)),
                    yStart: .value("Bottom", bar.bottom),
                    yEnd: .value("Top", bar.top),
                    width: .fixed(barWidth)
                )
                .foregroundStyle(bar.color)
                .cornerRadius(min(barWidth, CGFloat(bar.top - bar.bottom)) / 2)
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
            .chartXScale(domain: Double(-pastCount) - 0.5 ... Double(futureCount) + 0.5)
            .chartYScale(domain: 0 ... chartHeight)
            .opacity(isStale ? 0.38 : 1)
            .frame(width: CGFloat(slotCount) * slotWidth, height: chartHeight)
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }

    /// Lowest and highest forecast in mg/dL for every 5 minutes ahead, starting 5 minutes from now.
    private var forecastRange: [ForecastRange] {
        let details = state.detailedViewState
        if details.forecastDisplayType == "lines" {
            let count = details.forecastLines.map(\.values.count).max() ?? 0
            guard count > 1 else { return [] }
            return (1 ..< count).map { index -> ForecastRange in
                let values = details.forecastLines.compactMap { $0.values.indices.contains(index) ? $0.values[index] : nil }
                return ForecastRange(low: Double(values.min() ?? 0), high: Double(values.max() ?? 0))
            }
        }
        return zip(details.minForecast, details.maxForecast).dropFirst().map { ForecastRange(low: Double($0.0), high: Double($0.1)) }
    }

    private func color(for glucose: Double) -> Color {
        let isStatic = state.glucoseColorScheme == "staticColor"
        return Color.getDynamicGlucoseColor(
            glucoseValue: Decimal(glucose),
            highGlucoseColorValue: isStatic ? state.highGlucose : 220,
            lowGlucoseColorValue: isStatic ? state.lowGlucose : 55,
            targetGlucose: state.target,
            glucoseColorScheme: state.glucoseColorScheme
        )
    }

    private func makeBars(pastCount: Int, forecast: [ForecastRange]) -> [Bar] {
        let details = state.detailedViewState
        guard let latest = details.chart.map(\.date).max() else { return [] }

        // Readings, one per slot. A missed reading leaves a gap.
        var readings: [Int: Double] = [:]
        for item in details.chart {
            let slot = Int((item.date.timeIntervalSince(latest) / 300).rounded())
            guard slot >= -pastCount, slot <= 0, readings[slot] == nil || item.date == latest else { continue }
            readings[slot] = NSDecimalNumber(decimal: item.value).doubleValue
        }

        let everything = Array(readings.values) + forecast.map(\.low) + forecast.map(\.high)
        let bottomValue = min(56, (everything.min() ?? 56) - 9)
        let topValue = max(151, everything.max() ?? 151)
        let usable = chartHeight - glucoseBottom - Double(barWidth)
        func top(_ value: Double) -> Double {
            glucoseBottom + Double(barWidth) + max(0, (value - bottomValue) / (topValue - bottomValue)) * usable
        }

        var bars: [Bar] = []

        for (slot, value) in readings.sorted(by: { $0.key < $1.key }) {
            bars.append(Bar(
                id: "g\(slot)",
                slot: slot,
                bottom: glucoseBottom,
                top: top(value),
                color: slot == 0 ? .white : color(for: value)
            ))
        }

        // The forecast fades with distance. The fainter tip is the spread between its lowest and highest line.
        for (index, range) in forecast.enumerated() {
            let fade = 1 - 0.5 * Double(index) / Double(max(forecast.count - 1, 1))
            if range.high > range.low {
                bars.append(Bar(
                    id: "h\(index)",
                    slot: index + 1,
                    bottom: glucoseBottom,
                    top: top(range.high),
                    color: .orange.opacity(0.4 * fade)
                ))
            }
            bars.append(Bar(
                id: "f\(index)",
                slot: index + 1,
                bottom: glucoseBottom,
                top: top(range.low),
                color: .orange.opacity(fade)
            ))
        }

        // Insulin on board in hundredths of a unit: used so far (faint), still to act (bright).
        let past = details.iobHistory ?? []
        let ahead = isStale ? [] : (details.iobForecast ?? [])
        let insulinMax = Double(max(300, max(past.max() ?? 0, ahead.max() ?? 0)))
        func addInsulin(_ value: Int, slot: Int, color: Color) {
            guard value >= 5 else { return }
            bars.append(Bar(
                id: "i\(slot)",
                slot: slot,
                bottom: insulinTop - max(0.8, Double(value) / insulinMax * insulinTop),
                top: insulinTop,
                color: color
            ))
        }
        for (index, value) in past.prefix(pastCount + 1).enumerated() {
            addInsulin(value, slot: -index, color: .white.opacity(index == 0 && !isStale ? 0.85 : 0.34))
        }
        for (index, value) in ahead.prefix(forecast.count).enumerated() {
            addInsulin(value, slot: index + 1, color: .white.opacity(0.85))
        }

        return bars
    }
}
