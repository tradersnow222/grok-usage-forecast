import Charts
import GrokUsageForecast
import SwiftUI

struct SparkSample: Identifiable, Equatable {
    var id: Double { recordedAt.timeIntervalSinceReferenceDate }
    let recordedAt: Date
    /// Usage percent, matching the dashboard "used" reading.
    let percent: Double
}

// User rule: SwiftUI Charts, semantic colors, one view per file under 300 lines.
struct SparklineView: View {
    let samples: [SparkSample]
    var bandColor: Color = .green
    var height: CGFloat = 108
    var cycleStart: Date? = nil
    var cycleReset: Date? = nil
    var runOutAt: Date? = nil
    var projectedPercentAtReset: Double? = nil

    @State private var hoverDate: Date?

    var body: some View {
        if samples.count >= 2 {
            chartBlock
        }
    }

    private var chartBlock: some View {
        VStack(alignment: .leading, spacing: 12) {
            chartHeader
            scaledChart
                .frame(height: height)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    // User rule: quiet chart header, same caption style as the stat labels. Subtitle never truncates.
    private var chartHeader: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(PopoverCopy.chartTitle)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
                .lineLimit(1)
            Spacer()
            Text(PopoverCopy.chartSubtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    @ViewBuilder
    private var scaledChart: some View {
        if let start = cycleStart, let reset = cycleReset, reset > start {
            chart.chartXScale(domain: start...reset)
        } else {
            chart
        }
    }

    private var chart: some View {
        Chart {
            budgetMarks
            actualMarks
            forecastMarks
            hoverMarks
        }
        .chartLegend(.hidden)
        .chartYScale(domain: 0...100)
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 50, 100]) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    .foregroundStyle(Color.primary.opacity(0.08))
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text("\(Int(number))%")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: xTicks) { value in
                AxisValueLabel(anchor: xLabelAnchor(value)) {
                    if let date = value.as(Date.self) {
                        Text(PopoverCopy.resetDay(date))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            hoverDate = date(at: location, proxy: proxy, geometry: geometry)
                        case .ended:
                            hoverDate = nil
                        }
                    }
                if let selected, let plotFrame = proxy.plotFrame {
                    let frame = geometry[plotFrame]
                    let xInPlot = proxy.position(forX: selected.recordedAt) ?? frame.midX
                    let x = min(max(frame.origin.x + xInPlot, 64), max(geometry.size.width - 64, 64))
                    tooltip(selected)
                        .position(x: x, y: 16)
                }
            }
        }
    }

    @ChartContentBuilder
    private var budgetMarks: some ChartContent {
        if let start = cycleStart, let reset = cycleReset, reset > start {
            LineMark(
                x: .value("When", start),
                y: .value("Usage", 0),
                series: .value("Series", "Budget")
            )
            .foregroundStyle(Color.secondary.opacity(0.45))
            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            LineMark(
                x: .value("When", reset),
                y: .value("Usage", 100),
                series: .value("Series", "Budget")
            )
            .foregroundStyle(Color.secondary.opacity(0.45))
            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
    }

    @ChartContentBuilder
    private var actualMarks: some ChartContent {
        ForEach(samples) { sample in
            AreaMark(
                x: .value("When", sample.recordedAt),
                y: .value("Usage", sample.percent),
                series: .value("Series", "Actual")
            )
            .foregroundStyle(
                LinearGradient(
                    colors: [bandColor.opacity(0.26), bandColor.opacity(0.02)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .interpolationMethod(.monotone)

            LineMark(
                x: .value("When", sample.recordedAt),
                y: .value("Usage", sample.percent),
                series: .value("Series", "Actual")
            )
            .foregroundStyle(bandColor)
            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            .interpolationMethod(.monotone)
        }
    }

    @ChartContentBuilder
    private var forecastMarks: some ChartContent {
        if let segment = projection {
            let opacity = segment.hitsLimit ? 0.85 : 0.75
            LineMark(
                x: .value("When", segment.start.date),
                y: .value("Usage", segment.start.percent),
                series: .value("Series", "Forecast")
            )
            .foregroundStyle(bandColor.opacity(opacity))
            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            LineMark(
                x: .value("When", segment.end.date),
                y: .value("Usage", segment.end.percent),
                series: .value("Series", "Forecast")
            )
            .foregroundStyle(bandColor.opacity(opacity))
            .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            if segment.hitsLimit {
                PointMark(
                    x: .value("When", segment.end.date),
                    y: .value("Usage", segment.end.percent)
                )
                .foregroundStyle(bandColor)
                .symbolSize(28)
            }
        }
    }

    @ChartContentBuilder
    private var hoverMarks: some ChartContent {
        if let selected {
            RuleMark(x: .value("When", selected.recordedAt))
                .foregroundStyle(bandColor.opacity(0.55))
                .lineStyle(StrokeStyle(lineWidth: 1))
            PointMark(
                x: .value("When", selected.recordedAt),
                y: .value("Usage", selected.percent)
            )
            .foregroundStyle(bandColor)
            .symbolSize(48)
        }
    }

    /// Full-cycle dates when the window is valid, otherwise one tick per sample day.
    private var xTicks: [Date] {
        if let start = cycleStart, let reset = cycleReset, reset > start {
            return SparklineProjection.cycleAxisTicks(start: start, reset: reset)
        }
        return PopoverCopy.chartDayTicks(samples.map(\.recordedAt))
    }

    /// Keep the reset label inside the plot so the last date never clips.
    private func xLabelAnchor(_ value: AxisValue) -> UnitPoint {
        guard let date = value.as(Date.self), let last = xTicks.last else { return .top }
        return abs(date.timeIntervalSince(last)) < 1 ? .topTrailing : .top
    }

    private var projection: SparklineProjectionSegment? {
        let last = samples.last
        return SparklineProjection.segment(
            sampleCount: samples.count,
            lastRecordedAt: last?.recordedAt,
            lastPercent: last?.percent,
            cycleStart: cycleStart,
            cycleReset: cycleReset,
            runOutAt: runOutAt,
            projectedPercentAtReset: projectedPercentAtReset
        )
    }

    private var selected: SparkSample? {
        guard let hoverDate else { return nil }
        return samples.min {
            abs($0.recordedAt.timeIntervalSince(hoverDate)) < abs($1.recordedAt.timeIntervalSince(hoverDate))
        }
    }

    private var accessibilityText: String {
        let latest = samples[samples.count - 1].percent
        return "\(PopoverCopy.chartTitle). \(PopoverCopy.chartSubtitle). Latest \(caption(latest)) used"
    }

    private func tooltip(_ sample: SparkSample) -> some View {
        let used = sample.percent
        return VStack(alignment: .leading, spacing: 1) {
            Text(timestamp(sample.recordedAt))
            Text(ForecastDisplay.percentUsedText(used))
        }
        .font(.caption2.monospacedDigit())
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .allowsHitTesting(false)
    }

    private func date(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) -> Date? {
        let x: CGFloat
        if let plotFrame = proxy.plotFrame {
            let frame = geometry[plotFrame]
            x = location.x - frame.origin.x
            guard x >= 0, x <= frame.width else { return nil }
        } else {
            x = location.x
        }
        return proxy.value(atX: x, as: Date.self)
    }

    private func timestamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "MMM d, h:mm a"
        return formatter.string(from: date)
    }

    private func caption(_ value: Double) -> String {
        "\(ForecastDisplay.percentString(value))%"
    }
}
