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

    @State private var hoverDate: Date?

    var body: some View {
        if samples.count >= 2 {
            chartBlock
        }
    }

    private var chartBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            chartHeader
            chart
                .frame(height: height)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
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

    private var chart: some View {
        Chart {
            ForEach(samples) { sample in
                AreaMark(
                    x: .value("When", sample.recordedAt),
                    y: .value("Usage", sample.percent)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [bandColor.opacity(0.32), bandColor.opacity(0.03)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.monotone)

                LineMark(
                    x: .value("When", sample.recordedAt),
                    y: .value("Usage", sample.percent)
                )
                .foregroundStyle(bandColor)
                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                .interpolationMethod(.monotone)
            }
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
        .chartLegend(.hidden)
        .chartYScale(domain: 0...yMax)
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
            AxisMarks(values: dayTicks) { value in
                AxisValueLabel {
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

    /// One label per local calendar day, so Dec 18 cannot appear twice.
    private var dayTicks: [Date] {
        PopoverCopy.chartDayTicks(samples.map(\.recordedAt))
    }

    private var selected: SparkSample? {
        guard let hoverDate else { return nil }
        return samples.min {
            abs($0.recordedAt.timeIntervalSince(hoverDate)) < abs($1.recordedAt.timeIntervalSince(hoverDate))
        }
    }

    private var yMax: Double {
        max(100, samples.map(\.percent).max() ?? 100)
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
