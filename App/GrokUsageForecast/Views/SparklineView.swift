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
    var burnRateMode: BurnRateDisplayMode = .perDay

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
            SparklineAxisLabels(
                cycleStart: cycleStart,
                cycleReset: cycleReset,
                liveDate: liveSample?.recordedAt,
                runOutAt: atRiskRunOut
            )
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var chartHeader: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(PopoverCopy.chartTitle)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
                .lineLimit(1)
            Spacer()
            SparklineLegend(accent: bandColor)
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
                    .foregroundStyle(gridColor(value))
                AxisValueLabel {
                    if let number = value.as(Double.self) {
                        Text("\(Int(number))%")
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .chartXAxis(.hidden)
        .chartOverlay { proxy in
            GeometryReader { geometry in
                SparklineChartOverlay(
                    proxy: proxy,
                    geometry: geometry,
                    samples: samples,
                    bandColor: bandColor,
                    cycleStart: cycleStart,
                    cycleReset: cycleReset,
                    burnRateMode: burnRateMode,
                    projection: projection,
                    now: liveSample?.recordedAt ?? Date(),
                    hoverDate: $hoverDate
                )
            }
        }
    }

    private func gridColor(_ value: AxisValue) -> Color {
        let number = value.as(Double.self) ?? -1
        if number >= 99.5 { return Color.white.opacity(0.20) }
        if number <= 0.5 { return Color.white.opacity(0.13) }
        return Color.white.opacity(0.07)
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
            .foregroundStyle(bandColor.opacity(0.14))
            .interpolationMethod(.monotone)

            LineMark(
                x: .value("When", sample.recordedAt),
                y: .value("Usage", sample.percent),
                series: .value("Series", "Actual")
            )
            .foregroundStyle(bandColor)
            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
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
        }
    }

    @ChartContentBuilder
    private var hoverMarks: some ChartContent {
        if let reading = scrubReading {
            RuleMark(x: .value("When", reading.date))
                .foregroundStyle(bandColor.opacity(0.55))
                .lineStyle(StrokeStyle(lineWidth: 1))
            if reading.kind == .projected {
                PointMark(
                    x: .value("When", reading.date),
                    y: .value("Usage", reading.safeLimitPercent)
                )
                .foregroundStyle(Color.secondary.opacity(0.55))
                .symbolSize(28)
            }
            PointMark(
                x: .value("When", reading.date),
                y: .value("Usage", reading.percent)
            )
            .foregroundStyle(reading.kind == .projected ? bandColor.opacity(0.8) : bandColor)
            .symbolSize(reading.kind == .projected ? 36 : 48)
        }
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

    private var liveSample: SparkSample? { samples.last }

    private var atRiskRunOut: Date? {
        guard projection?.hitsLimit == true else { return nil }
        return projection?.end.date
    }

    private var scrubReading: SparklineScrubReading? {
        guard let hoverDate else { return nil }
        let points = samples.map { SparklineScrubPoint(date: $0.recordedAt, percent: $0.percent) }
        if let cycleStart, let cycleReset {
            return SparklineScrub.reading(
                at: hoverDate,
                now: liveSample?.recordedAt ?? Date(),
                samples: points,
                projection: projection,
                cycleStart: cycleStart,
                cycleReset: cycleReset
            )
        }
        guard let used = SparklineScrub.usedPercent(at: hoverDate, samples: points) else { return nil }
        return SparklineScrubReading(date: hoverDate, kind: .used, percent: used, safeLimitPercent: 0)
    }

    private var accessibilityText: String {
        let latest = samples[samples.count - 1].percent
        let limit = SparklineChartLayout.safeLimitLabel(
            mode: burnRateMode,
            cycleStart: cycleStart,
            cycleReset: cycleReset
        )
        return "\(PopoverCopy.chartTitle). \(SparklineChartLayout.usedLegend). \(SparklineChartLayout.projectedLegend). \(limit). Latest \(caption(latest)) used"
    }

    private func caption(_ value: Double) -> String {
        "\(ForecastDisplay.percentString(value))%"
    }
}

private struct SparklineLegend: View {
    let accent: Color

    var body: some View {
        HStack(spacing: 10) {
            legendItem(title: SparklineChartLayout.usedLegend, dashed: false)
            legendItem(title: SparklineChartLayout.projectedLegend, dashed: true)
        }
        .accessibilityHidden(true)
    }

    private func legendItem(title: String, dashed: Bool) -> some View {
        HStack(spacing: 4) {
            Capsule()
                .fill(dashed ? Color.clear : accent)
                .overlay {
                    if dashed {
                        Capsule()
                            .stroke(accent, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                    }
                }
                .frame(width: 12, height: 2.5)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}
