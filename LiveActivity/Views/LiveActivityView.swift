import ActivityKit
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
        let state = context.state
        let isMgdL = state.unit == "mg/dL"

        // TODO: workaround for now: set low value to 55, to have dynamic color shades between 55 and user-set low (approx. 70); same for high glucose
        let hardCodedLow = isMgdL ? Decimal(55) : 55.asMmolL
        let hardCodedHigh = isMgdL ? Decimal(220) : 220.asMmolL

        return Color.getDynamicGlucoseColor(
            glucoseValue: Decimal(string: state.bg) ?? 100,
            highGlucoseColorValue: !hasStaticColorScheme ? hardCodedHigh :
                (isMgdL ? state.highGlucose : state.highGlucose.asMmolL),
            lowGlucoseColorValue: !hasStaticColorScheme ? hardCodedLow : (isMgdL ? state.lowGlucose : state.lowGlucose.asMmolL),
            targetGlucose: isMgdL ? state.target : state.target.asMmolL,
            glucoseColorScheme: state.glucoseColorScheme
        )
    }

    var body: some View {
        if isWatchOS, context.state.useDetailedViewWatchOS {
            VStack {
                LiveActivityBGLabelWatchView(context: context, glucoseColor: glucoseColor)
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
            // Personal build: compact one-line lock screen layout (option D).
            LiveActivityCompactLockScreenView(context: context)
        } else {
            Group {
                if context.state.isInitialState {
                    Text("Live Activity Expired. Open Trio to Refresh").minimumScaleFactor(0.01)
                } else {
                    HStack(spacing: 3) {
                        LiveActivityBGAndTrendView(context: context, size: .expanded, glucoseColor: glucoseColor).font(.title)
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
            .addLiveActivityModifiers(isWatchOS: false)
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
        LiveActivityBGAndTrendView(context: context, size: .compact, glucoseColor: glucoseColor).padding(.leading, 4)
    }
}

struct LiveActivityCompactTrailingView: View {
    var context: ActivityViewContext<LiveActivityAttributes>
    var glucoseColor: Color

    var body: some View {
        LiveActivityGlucoseDeltaLabelView(context: context, glucoseColor: glucoseColor).padding(.trailing, 4)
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

// MARK: - Personal build: compact lock screen Live Activity

/// One line, about 40 pt tall: glucose and trend, change, carbs on board,
/// last update, then a small chart with the prediction in orange.
struct LiveActivityCompactLockScreenView: View {
    var context: ActivityViewContext<LiveActivityAttributes>

    private var updatedText: String {
        guard let date = context.state.date else { return "--" }
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private var separator: some View {
        Rectangle()
            .fill(Color.white.opacity(0.3))
            .frame(width: 0.5, height: 16)
    }

    var body: some View {
        let detailed = context.state.detailedViewState

        HStack(spacing: 10) {
            HStack(spacing: 4) {
                Text(context.state.bg)
                    .font(.system(size: 19, weight: .semibold))
                    .strikethrough(context.isStale, pattern: .solid, color: .red.opacity(0.6))
                if !context.isStale, let direction = context.state.direction {
                    Text(direction)
                        .font(.system(size: 17, weight: .semibold))
                }
            }
            .foregroundStyle(context.isStale ? Color.white.opacity(0.6) : Color.white)

            Text(context.state.change.isEmpty ? "--" : context.state.change)
                .font(.system(size: 14))
                .foregroundStyle(Color.white.opacity(0.85))

            separator

            Text("\(detailed.cob) g")
                .font(.system(size: 14))
                .foregroundStyle(Color.white.opacity(0.85))

            separator

            Text(updatedText)
                .font(.system(size: 14))
                .foregroundStyle(context.isStale ? Color.red.opacity(0.8) : Color.white.opacity(0.85))

            LiveActivityCompactChartView(context: context, additionalState: detailed)
                .frame(maxWidth: .infinity)
                .frame(height: 22)
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, 16)
        .frame(height: 40)
        .overlay(
            ContainerRelativeShape()
                .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5)
        )
        .privacySensitive()
        .activityBackgroundTint(Color.black.opacity(0.6))
        .activitySystemActionForegroundColor(Color.white)
    }
}

/// Small chart for the compact lock screen view: white glucose line, dashed
/// white target range, and the prediction (cone or lines) in orange.
struct LiveActivityCompactChartView: View {
    var context: ActivityViewContext<LiveActivityAttributes>
    var additionalState: LiveActivityAttributes.ContentAdditionalState

    private let predictionColor = Color.orange

    var body: some View {
        let state = context.state
        let isMgdL = state.unit == "mg/dL"
        let maxThreshold: Decimal = 300

        let chartMin = additionalState.chart.min(by: { $0.value < $1.value })?.value ?? 39
        let chartMax = additionalState.chart.max(by: { $0.value < $1.value })?.value ?? maxThreshold
        let forecastMin = additionalState.minForecast.min().map { Decimal($0) } ?? chartMin
        let forecastMax = min(additionalState.maxForecast.max().map { Decimal($0) } ?? chartMax, maxThreshold)
        let minValue = min(min(chartMin, forecastMin), 39)
        let maxValue = max(max(chartMax, forecastMax), maxThreshold)

        let low = isMgdL ? state.lowGlucose : state.lowGlucose.asMmolL
        let high = isMgdL ? state.highGlucose : state.highGlucose.asMmolL

        let hasForecast = !additionalState.minForecast.isEmpty || !additionalState.forecastLines.isEmpty
        let now = Date()
        let startDate = Calendar.current.date(byAdding: .hour, value: -6, to: now) ?? now
        let endDate: Date = {
            guard hasForecast, let anchorDate = state.date else { return now }
            let forecastCount = max(
                additionalState.minForecast.count,
                additionalState.forecastLines.max(by: { $0.values.count < $1.values.count })?.values.count ?? 0
            )
            return max(now, anchorDate.addingTimeInterval(TimeInterval(forecastCount * 300)))
        }()

        Chart {
            RuleMark(y: .value("High", high))
                .foregroundStyle(Color.white.opacity(0.35))
                .lineStyle(.init(lineWidth: 0.75, dash: [2, 3]))

            RuleMark(y: .value("Low", low))
                .foregroundStyle(Color.white.opacity(0.35))
                .lineStyle(.init(lineWidth: 0.75, dash: [2, 3]))

            if hasForecast, let anchorDate = state.date {
                if additionalState.forecastDisplayType == "lines" {
                    forecastLines(anchorDate: anchorDate, isMgdL: isMgdL)
                } else {
                    forecastCone(anchorDate: anchorDate, isMgdL: isMgdL, maxValue: maxValue)
                }
            }

            ForEach(additionalState.chart, id: \.self) { item in
                LineMark(
                    x: .value("Time", item.date),
                    y: .value("Value", isMgdL ? item.value : item.value.asMmolL),
                    series: .value("Type", "glucose")
                )
                .foregroundStyle(Color.white)
                .lineStyle(.init(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.monotone)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartYScale(domain: isMgdL ? minValue ... maxValue : minValue.asMmolL ... maxValue.asMmolL)
        .chartXScale(domain: startDate ... endDate)
    }

    private func timeForIndex(_ index: Int, anchorDate: Date) -> Date {
        anchorDate.addingTimeInterval(TimeInterval(index * 300))
    }

    private func forecastCone(anchorDate: Date, isMgdL: Bool, maxValue: Decimal) -> some ChartContent {
        let minForecast = additionalState.minForecast
        let maxForecast = additionalState.maxForecast
        let cappedMax = isMgdL ? maxValue : maxValue.asMmolL
        let count = min(minForecast.count, maxForecast.count)

        let coneData: [(date: Date, yMin: Decimal, yMax: Decimal)] = (0 ..< count).map { index in
            let xValue = timeForIndex(index, anchorDate: anchorDate)
            let yMin: Decimal
            let yMax: Decimal
            if minForecast[index] == maxForecast[index] {
                let base = isMgdL ? Decimal(minForecast[index]) : Decimal(minForecast[index]).asMmolL
                yMin = base - 1
                yMax = base + 1
            } else {
                yMin = isMgdL ? Decimal(minForecast[index]) : Decimal(minForecast[index]).asMmolL
                yMax = isMgdL ? Decimal(maxForecast[index]) : Decimal(maxForecast[index]).asMmolL
            }
            return (date: xValue, yMin: min(yMin, cappedMax), yMax: min(yMax, cappedMax))
        }

        return ForEach(coneData.indices, id: \.self) { i in
            AreaMark(
                x: .value("Time", coneData[i].date),
                yStart: .value("Min", coneData[i].yMin),
                yEnd: .value("Max", coneData[i].yMax)
            )
            .foregroundStyle(predictionColor.opacity(0.6))
            .interpolationMethod(.linear)
        }
    }

    private func forecastLines(anchorDate: Date, isMgdL: Bool) -> some ChartContent {
        let points: [(series: String, date: Date, value: Decimal)] = additionalState.forecastLines.flatMap { line in
            line.values.enumerated().map { index, value in
                let displayValue = isMgdL ? Decimal(value) : Decimal(value).asMmolL
                return (series: line.type, date: timeForIndex(index, anchorDate: anchorDate), value: displayValue)
            }
        }

        return ForEach(0 ..< points.count, id: \.self) { i in
            LineMark(
                x: .value("Time", points[i].date),
                y: .value("Value", points[i].value),
                series: .value("Type", points[i].series)
            )
            .foregroundStyle(predictionColor)
            .lineStyle(.init(lineWidth: 1.25))
            .interpolationMethod(.linear)
        }
    }
}
