import Foundation
import SwiftUI
import WidgetKit

// Lock screen widgets: one double space ("Readings") and four single space ones.
// iOS draws them in one colour, so shape does the work colour does on the strip:
// solid bars are readings, the brightest is now, hollow ones are the forecast.

// MARK: - Data

struct LockScreenEntry {
    let date: Date
    let state: LiveActivityAttributes.ContentState?

    var readingDate: Date? { state?.detailedViewState.chart.map(\.date).max() }

    private var age: TimeInterval {
        readingDate.map { date.timeIntervalSince($0) } ?? .greatestFiniteMagnitude
    }

    /// iOS limits how often widgets refresh, so a reading can be old without anything being wrong.
    /// After 12 minutes the round widgets show its time in place of the arrow and change.
    var isOld: Bool { age >= 12 * 60 }
    /// After 30 minutes the reading is dimmed and the forecast goes.
    var isStale: Bool { age >= 30 * 60 }
    /// After 2 hours no number is shown at all.
    var isExpired: Bool { age >= 120 * 60 }

    var time: String { readingDate?.formatted(date: .omitted, time: .shortened) ?? "--" }
    var glucoseText: String { isExpired ? "--" : state?.bg ?? "--" }
    var change: String { state.map { $0.change.isEmpty ? "--" : $0.change } ?? "--" }
    var glucose: Double? { isExpired ? nil : state?.glucose.map { NSDecimalNumber(decimal: $0).doubleValue } }
    var isWide: Bool { glucoseText.count > 3 }

    /// Close to low, low, or high. The same limits as the strip.
    var needsAttention: Bool {
        guard let state, let glucose = state.glucose, !isExpired else { return false }
        return glucose < state.lowGlucose + 9 || glucose > state.highGlucose
    }

    /// Trend arrows to draw: two or three mean a fast rise or fall.
    var arrowCount: Int {
        guard let direction = state?.direction, !isExpired else { return 0 }
        return min(direction.unicodeScalars.filter { ["↑", "↗", "→", "↘", "↓"].contains($0) }.count, 3)
    }

    var forecast: [Double] {
        guard let state, !isStale else { return [] }
        return LiveActivityForecastRange.ranges(for: state).map { ($0.low + $0.high) / 2 }
    }

    func text(mgdL value: Double) -> String {
        state?.unit == "mg/dL"
            ? "\(Int(value.rounded()))"
            : NSDecimalNumber(decimal: Decimal(value).asMmolL).doubleValue.formatted(.number.precision(.fractionLength(1)))
    }

    /// Readings by 5 minute slot, 0 being the latest. A missed reading leaves a gap.
    var readings: [Int: Double] {
        guard let state, let latest = readingDate else { return [:] }
        var slots: [Int: Double] = [:]
        for item in state.detailedViewState.chart {
            let slot = Int((item.date.timeIntervalSince(latest) / 300).rounded())
            if slots[slot] == nil || item.date == latest {
                slots[slot] = NSDecimalNumber(decimal: item.value).doubleValue
            }
        }
        return slots
    }

    /// Insulin on board in units at the time of this entry. It wears off as Trio projected,
    /// so it stays right between refreshes. Nil once the projection runs out.
    var insulin: Double? {
        guard let state else { return nil }
        let start = state.date ?? readingDate ?? date
        let steps = Int(date.timeIntervalSince(start) / 300)
        guard steps > 0 else { return NSDecimalNumber(decimal: state.detailedViewState.iob).doubleValue }
        let projection = state.detailedViewState.iobForecast ?? []
        return projection.indices.contains(steps - 1) ? Double(projection[steps - 1]) / 100 : nil
    }

    /// The most insulin on board since it was last at zero, in units.
    var insulinPeak: Double {
        let history = state?.detailedViewState.iobHistory ?? []
        return Double(history.prefix { $0 >= 5 }.max() ?? 0) / 100
    }

    var insulinText: String {
        guard let insulin else { return "--" }
        // Avoids "-0.0"
        let value = abs(insulin) < 0.05 ? 0 : insulin
        return value.formatted(.number.precision(.fractionLength(1)))
    }
    var carbsText: String { state.map { "\($0.detailedViewState.cob) g" } ?? "--" }

    var spoken: String {
        guard glucose != nil else { return "No recent reading" }
        return "Glucose \(glucoseText), change \(change), at \(time)"
    }
}

// MARK: - Parts

private struct TrendArrows: View {
    let entry: LockScreenEntry
    let size: CGFloat

    var body: some View {
        HStack(spacing: -size * 0.1) {
            ForEach(0 ..< entry.arrowCount, id: \.self) { _ in
                Image(systemName: "arrow.right")
                    .font(.system(size: size, weight: .bold))
                    .rotationEffect(.degrees(entry.state?.detailedViewState.rotationDegrees ?? 0))
            }
        }
    }
}

/// A row of bars, one for every 5 minutes. Past ones brighten towards now, the forecast fades with distance.
private struct ReadingBars: View {
    let entry: LockScreenEntry
    let count: Int
    let forecastCount: Int
    let barWidth: CGFloat
    var opacityOfOldest = 0.2

    var body: some View {
        let forecast = Array(entry.forecast.prefix(forecastCount))
        let pastCount = count - 1 - forecast.count
        let readings = entry.readings.filter { $0.key >= -pastCount && $0.key <= 0 }
        let everything = Array(readings.values) + forecast
        let bottom = min(56, (everything.min() ?? 56) - 11)
        let top = max(148, everything.max() ?? 148)

        GeometryReader { proxy in
            let pitch = (proxy.size.width - barWidth) / CGFloat(max(count - 1, 1))
            let height = { (value: Double) -> CGFloat in
                barWidth + CGFloat(max(0, (value - bottom) / (top - bottom))) * (proxy.size.height - barWidth)
            }

            ZStack(alignment: .topLeading) {
                ForEach(readings.keys.sorted(), id: \.self) { slot in
                    let barHeight = height(readings[slot] ?? 0)
                    Capsule()
                        .fill(Color.white.opacity(opacity(slot: slot, pastCount: pastCount)))
                        .frame(width: barWidth, height: barHeight)
                        .offset(x: CGFloat(slot + pastCount) * pitch, y: proxy.size.height - barHeight)
                }
                ForEach(forecast.indices, id: \.self) { index in
                    let barHeight = height(forecast[index])
                    let opacity = 0.95 - 0.55 * Double(index + 1) / Double(max(forecast.count, 1))
                    Capsule()
                        .strokeBorder(Color.white.opacity(opacity), lineWidth: barWidth * 0.24)
                        .background(Capsule().fill(Color.white.opacity(opacity * 0.16)))
                        .frame(width: barWidth, height: barHeight)
                        .offset(x: CGFloat(pastCount + 1 + index) * pitch, y: proxy.size.height - barHeight)
                }
            }
        }
    }

    private func opacity(slot: Int, pastCount: Int) -> Double {
        guard slot < 0 else { return 1 }
        let position = 1 + Double(slot) / Double(max(pastCount, 1))
        return opacityOfOldest + (0.75 - opacityOfOldest) * position * position * (3 - 2 * position)
    }
}

/// Insulin on board as one shape that thins out as it wears off. Values run from 0 to 1.
private struct InsulinRibbon: Shape {
    let values: [Double]
    let pitch: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard values.count > 1 else { return path }
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        for (index, value) in values.enumerated() {
            path.addLine(to: CGPoint(x: rect.minX + CGFloat(index) * pitch, y: rect.minY + CGFloat(value) * rect.height))
        }
        path.addLine(to: CGPoint(x: rect.minX + CGFloat(values.count - 1) * pitch, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Double space

struct LockScreenReadingsView: View {
    let entry: LockScreenEntry

    private let count = 36
    private let forecastCount = 12

    var body: some View {
        GeometryReader { proxy in
            // Drawn on a grid of 143 x 60, scaled to the space iOS gives.
            let unit = min(proxy.size.width / 143, proxy.size.height / 60)

            VStack(spacing: 0) {
                top(unit).frame(height: 21 * unit)
                graph(unit, width: proxy.size.width)
                    .frame(height: 23 * unit)
                    .padding(.top, 4 * unit)
                bottom(unit).frame(height: 10 * unit)
                    .padding(.top, unit)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .foregroundStyle(Color.white)
        .monospacedDigit()
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.spoken)
    }

    private func top(_ unit: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 5.5 * unit) {
            Group {
                if entry.needsAttention {
                    // Black on white comes out as a cut-out number in a solid block.
                    Text(entry.glucoseText)
                        .font(.system(size: (entry.isWide ? 21 : 23) * unit, weight: .bold))
                        .tracking(-0.6 * unit)
                        .foregroundStyle(Color.black)
                        .frame(height: 22 * unit)
                        .padding(.horizontal, 4 * unit)
                        .background(RoundedRectangle(cornerRadius: 7 * unit, style: .continuous).fill(Color.white))
                } else {
                    Text(entry.glucoseText)
                        .font(.system(size: (entry.isWide ? 25 : 27.5) * unit, weight: .semibold))
                        .tracking(-0.75 * unit)
                        .frame(height: 21 * unit)
                }
            }
            .opacity(entry.isStale ? 0.5 : 1)
            .fixedSize()

            if !entry.isStale {
                VStack(alignment: .leading, spacing: unit) {
                    TrendArrows(entry: entry, size: 10 * unit).frame(height: 10.5 * unit)
                    Text(entry.change)
                        .font(.system(size: 11.5 * unit, weight: .medium))
                        .opacity(0.85)
                        .frame(height: 9.5 * unit)
                }
                .fixedSize()
            }

            Spacer(minLength: 0)

            if let predicted = entry.forecast.last {
                VStack(alignment: .trailing, spacing: unit) {
                    Text(entry.text(mgdL: predicted))
                        .font(.system(size: 14.5 * unit, weight: .semibold))
                        .frame(height: 10.5 * unit)
                    Text(entry.forecast.count == forecastCount ? "in 1 h" : "in \(entry.forecast.count * 5) min")
                        .font(.system(size: 10.5 * unit, weight: .medium))
                        .opacity(0.66)
                        .frame(height: 9.5 * unit)
                }
                .fixedSize()
            }
        }
    }

    private func graph(_ unit: CGFloat, width: CGFloat) -> some View {
        let barWidth = 2.4 * unit
        let pitch = (width - barWidth) / CGFloat(count - 1)
        let ahead = entry.forecast.count
        let pastCount = count - 1 - ahead
        let history = entry.state?.detailedViewState.iobHistory ?? []
        let projection = entry.state?.detailedViewState.iobForecast ?? []
        // Hundredths of a unit, from the oldest bar to now, and from now to the last forecast bar.
        let past = (0 ... pastCount).reversed().map { history.indices.contains($0) ? Double(history[$0]) : 0 }
        let next = [past.last ?? 0] + (0 ..< ahead).map { projection.indices.contains($0) ? Double(projection[$0]) : 0 }
        let largest = max(300, max(past.max() ?? 0, next.max() ?? 0))
        let hasInsulin = !entry.isExpired && (past + next).contains { $0 >= 5 }

        return VStack(alignment: .leading, spacing: 1.8 * unit) {
            ReadingBars(entry: entry, count: count, forecastCount: forecastCount, barWidth: barWidth)
                .frame(height: (hasInsulin ? 17 : 20) * unit)
            if hasInsulin {
                HStack(spacing: 0) {
                    InsulinRibbon(values: past.map { $0 / largest }, pitch: pitch)
                        .fill(LinearGradient(
                            colors: [Color.white.opacity(0.12), Color.white.opacity(0.42)],
                            startPoint: .leading,
                            endPoint: .trailing
                        ))
                        .frame(width: CGFloat(pastCount) * pitch)
                    if ahead > 0 {
                        InsulinRibbon(values: next.map { $0 / largest }, pitch: pitch)
                            .fill(Color.white.opacity(0.95))
                            .frame(width: CGFloat(ahead) * pitch)
                    }
                }
                .frame(height: 4 * unit)
                .padding(.leading, barWidth / 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(entry.isExpired ? 0 : entry.isStale ? 0.5 : 1)
    }

    private func bottom(_ unit: CGFloat) -> some View {
        ZStack {
            HStack {
                Text("\(entry.insulinText) U")
                Spacer(minLength: 0)
                Text(entry.time).opacity(entry.isOld ? 1 : 0.66)
            }
            Text(entry.carbsText)
        }
        .font(.system(size: 10.5 * unit, weight: .medium))
    }
}

// MARK: - Single space

/// Lays out a round widget on a grid of 60 x 60, scaled to the space iOS gives.
private struct RoundCanvas<Content: View>: View {
    @ViewBuilder let content: (CGFloat) -> Content

    var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            ZStack { content(side / 60) }
                .frame(width: side, height: side)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .foregroundStyle(Color.white)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

/// A dial from low to high. The dot is now, the small ring is in 1 hour.
struct LockScreenRangeView: View {
    let entry: LockScreenEntry

    // 2 to 14 mmol/L, in mg/dL
    private func position(_ value: Double) -> Double { min(max((value - 36) / 216, 0), 1) }

    private struct Segment: Identifiable {
        let id: Int
        let from: Double
        let to: Double
        let opacity: Double
    }

    /// Below, in and above range, with room left for the dot and the ring.
    private func segments(cuts: [(at: Double, half: Double)]) -> [Segment] {
        let low = position(NSDecimalNumber(decimal: entry.state?.lowGlucose ?? 70).doubleValue)
        let high = position(NSDecimalNumber(decimal: entry.state?.highGlucose ?? 180).doubleValue)
        let gap = 0.0255
        var pieces = [(0.0, low - gap, 0.32), (low + gap, high - gap, 0.85), (high + gap, 1.0, 0.32)]
        for cut in cuts {
            pieces = pieces.flatMap { piece in
                [
                    (piece.0, min(piece.1, cut.at - cut.half), piece.2),
                    (max(piece.0, cut.at + cut.half), piece.1, piece.2)
                ]
            }
        }
        return pieces.filter { $0.1 - $0.0 > 0.005 }.enumerated().map {
            Segment(id: $0.offset, from: $0.element.0, to: $0.element.1, opacity: $0.element.2)
        }
    }

    private func point(_ position: Double, _ unit: CGFloat) -> CGPoint {
        let angle = (135 + 270 * position) * Double.pi / 180
        return CGPoint(x: CGFloat(30 + 27 * cos(angle)) * unit, y: CGFloat(30 + 27 * sin(angle)) * unit)
    }

    var body: some View {
        let now = entry.glucose.map(position)
        let predicted: Double? = {
            guard let last = entry.forecast.last, let glucose = entry.glucose, abs(last - glucose) > 9 else { return nil }
            return position(last)
        }()
        let cuts = [now.map { (at: $0, half: 0.058) }, predicted.map { (at: $0, half: 0.0546) }].compactMap { $0 }

        RoundCanvas { unit in
            ForEach(segments(cuts: cuts)) { segment in
                Circle()
                    .inset(by: 3 * unit)
                    .trim(from: segment.from * 0.75, to: segment.to * 0.75)
                    .stroke(Color.white.opacity(segment.opacity), style: StrokeStyle(lineWidth: 5 * unit, lineCap: .round))
                    .rotationEffect(.degrees(135))
            }
            if let predicted {
                Circle()
                    .stroke(Color.white, lineWidth: 1.3 * unit)
                    .frame(width: 4.6 * unit, height: 4.6 * unit)
                    .position(point(predicted, unit))
            }
            if let now {
                Circle()
                    .fill(Color.white)
                    .frame(width: 6.8 * unit, height: 6.8 * unit)
                    .position(point(now, unit))
            }
            Text(entry.glucoseText)
                .font(.system(size: (entry.isWide ? 19 : 22) * unit, weight: .semibold))
                .tracking(-0.6 * unit)
                .frame(width: 44 * unit)
                .position(x: 30 * unit, y: 29.5 * unit)
            if entry.isOld {
                Text(entry.time)
                    .font(.system(size: 9.5 * unit, weight: .medium))
                    .frame(width: 30 * unit)
                    .position(x: 30 * unit, y: 50 * unit)
            } else {
                TrendArrows(entry: entry, size: 11 * unit)
                    .position(x: 30 * unit, y: 50.5 * unit)
            }
        }
        .opacity(entry.isStale ? 0.6 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.spoken)
    }
}

/// Glucose, arrow and change. The circle turns solid when close to low, or high.
struct LockScreenTrendView: View {
    let entry: LockScreenEntry

    var body: some View {
        let isSolid = entry.needsAttention && !entry.isStale

        RoundCanvas { unit in
            if isSolid {
                Circle().fill(Color.white)
            } else {
                AccessoryWidgetBackground().clipShape(Circle())
            }
            Group {
                if !entry.isOld {
                    TrendArrows(entry: entry, size: 12 * unit)
                        .position(x: 30 * unit, y: 12.5 * unit)
                }
                Text(entry.glucoseText)
                    .font(.system(size: (entry.isWide ? 21 : 25) * unit, weight: .semibold))
                    .tracking(-0.7 * unit)
                    .frame(width: 54 * unit)
                    .position(x: 30 * unit, y: 29.7 * unit)
                Text(entry.isOld ? entry.time : entry.change)
                    .font(.system(size: 12 * unit, weight: .medium))
                    .frame(width: 42 * unit)
                    .position(x: 30 * unit, y: 46.8 * unit)
            }
            .foregroundStyle(isSolid ? Color.black : Color.white)
        }
        .opacity(entry.isStale ? 0.6 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.spoken)
    }
}

/// Glucose with a short graph: about an hour behind and 20 minutes ahead.
struct LockScreenMiniView: View {
    let entry: LockScreenEntry

    var body: some View {
        RoundCanvas { unit in
            AccessoryWidgetBackground().clipShape(Circle())
            HStack(spacing: 2 * unit) {
                Text(entry.glucoseText)
                    .font(.system(size: (entry.isWide ? 17 : 20) * unit, weight: .semibold))
                    .tracking(-0.6 * unit)
                if !entry.isOld {
                    TrendArrows(entry: entry, size: 9.5 * unit)
                }
            }
            .frame(width: 52 * unit)
            .position(x: 30 * unit, y: 19 * unit)
            if entry.isOld {
                Text(entry.time)
                    .font(.system(size: 12 * unit, weight: .medium))
                    .frame(width: 42 * unit)
                    .position(x: 30 * unit, y: 40 * unit)
            } else {
                ReadingBars(entry: entry, count: 16, forecastCount: 4, barWidth: 1.8 * unit, opacityOfOldest: 0.35)
                    .frame(width: 44 * unit, height: 16 * unit)
                    .position(x: 30 * unit, y: 40 * unit)
            }
        }
        .opacity(entry.isStale ? 0.6 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.spoken)
    }
}

/// Insulin on board. The ring empties as it is used up.
struct LockScreenInsulinView: View {
    let entry: LockScreenEntry

    var body: some View {
        let insulin = max(entry.insulin ?? 0, 0)
        let peak = max(entry.insulinPeak, insulin)

        Gauge(value: peak >= 0.05 ? min(insulin / peak, 1) : 0) {
            Text("Insulin")
        } currentValueLabel: {
            VStack(spacing: -2) {
                Text(entry.insulinText)
                    .font(.system(size: 20, weight: .semibold))
                Text("units")
                    .font(.system(size: 10.5, weight: .medium))
                    .opacity(0.8)
            }
            .monospacedDigit()
            .lineLimit(1)
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(Color.white)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Insulin on board \(entry.insulinText) units")
    }
}
