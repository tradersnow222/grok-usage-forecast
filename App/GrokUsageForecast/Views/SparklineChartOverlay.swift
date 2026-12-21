import Charts
import GrokUsageForecast
import SwiftUI

// User rule: overlay chrome stays in its own file under 300 lines.
struct SparklineChartOverlay: View {
    let proxy: ChartProxy
    let geometry: GeometryProxy
    let samples: [SparkSample]
    let bandColor: Color
    let cycleStart: Date?
    let cycleReset: Date?
    let burnRateMode: BurnRateDisplayMode
    let projection: SparklineProjectionSegment?
    @Binding var hoverDate: Date?

    var body: some View {
        ZStack(alignment: .topLeading) {
            hoverLayer
            if let plot = plotRect {
                annotationLayer(plot: plot)
            }
            if let selected, let plot = plotRect {
                tooltip(selected)
                    .position(x: tooltipX(selected, plot: plot), y: plot.minY + 16)
            }
        }
    }

    private var hoverLayer: some View {
        Rectangle()
            .fill(Color.clear)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    hoverDate = date(at: location)
                case .ended:
                    hoverDate = nil
                }
            }
    }

    @ViewBuilder
    private func annotationLayer(plot: CGRect) -> some View {
        let side = curveSide
        let placement = SparklineChartLayout.safeLimitPlacement(
            plotWidth: plot.width,
            plotHeight: plot.height,
            side: side
        )
        todayHairline(plot: plot)
        resetRule(plot: plot)
        liveCursor(plot: plot)
        safeLimitLabel(placement: placement, plot: plot)
        if side == .atRisk, let runOut = projection?.end.date, projection?.hitsLimit == true {
            atRiskMarks(runOut: runOut, plot: plot)
        } else if let projection, let reset = cycleReset {
            onTrackPill(projection: projection, reset: reset, plot: plot)
        }
    }

    private func todayHairline(plot: CGRect) -> some View {
        Rectangle()
            .fill(Color.white.opacity(0.12))
            .frame(width: 1, height: plot.height)
            .position(x: liveX(plot: plot), y: plot.midY)
            .allowsHitTesting(false)
    }

    private func resetRule(plot: CGRect) -> some View {
        Rectangle()
            .fill(Color.white.opacity(0.16))
            .frame(width: 1, height: plot.height)
            .position(x: plot.maxX, y: plot.midY)
            .allowsHitTesting(false)
    }

    private func liveCursor(plot: CGRect) -> some View {
        let point = CGPoint(x: liveX(plot: plot), y: yPosition(percent: liveSample?.percent ?? 0, plot: plot))
        return ZStack {
            Circle()
                .fill(cardBackground)
                .frame(width: 12, height: 12)
            Circle()
                .stroke(bandColor, lineWidth: 1.5)
                .frame(width: 9, height: 9)
            Circle()
                .fill(Color.white)
                .frame(width: 1.5, height: 1.5)
        }
        .position(point)
        .allowsHitTesting(false)
    }

    private func safeLimitLabel(placement: SparklineSafeLimitPlacement, plot: CGRect) -> some View {
        Text(
            SparklineChartLayout.safeLimitLabel(
                mode: burnRateMode,
                cycleStart: cycleStart,
                cycleReset: cycleReset
            )
        )
        .font(.system(size: 9, weight: .medium))
        .foregroundStyle(.secondary)
        .rotationEffect(.radians(placement.rotationRadians))
        .position(
            x: plot.minX + placement.label.x,
            y: plot.minY + placement.label.y
        )
        .allowsHitTesting(false)
    }

    private func onTrackPill(projection: SparklineProjectionSegment, reset: Date, plot: CGRect) -> some View {
        let text = SparklineChartLayout.onTrackPillText(
            percent: projection.end.percent,
            reset: reset
        )
        let size = CGSize(width: SparklineChartLayout.estimatedPillWidth(text), height: 18)
        let endY = yPosition(percent: projection.end.percent, plot: plot) - plot.minY
        let center = SparklineChartLayout.onTrackPillCenter(
            endpointY: endY,
            pillWidth: size.width,
            pillHeight: size.height,
            plotWidth: plot.width,
            plotHeight: plot.height
        )
        return pill(text: text, tint: Color.green)
            .position(x: plot.minX + center.x, y: plot.minY + center.y)
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private func atRiskMarks(runOut: Date, plot: CGRect) -> some View {
        let beaconX = xPosition(date: runOut, plot: plot)
        let beaconY = yPosition(percent: 100, plot: plot)
        let coral = Color(red: 1.0, green: 0.45, blue: 0.38)
        Path { path in
            path.move(to: CGPoint(x: beaconX, y: beaconY))
            path.addLine(to: CGPoint(x: beaconX, y: plot.maxY))
        }
        .stroke(coral.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        .allowsHitTesting(false)

        ZStack {
            Circle()
                .fill(coral.opacity(0.28))
                .frame(width: 16, height: 16)
            Circle()
                .fill(coral)
                .frame(width: 7, height: 7)
        }
        .position(x: beaconX, y: beaconY)
        .allowsHitTesting(false)

        let text = SparklineChartLayout.runOutPillText(runOut)
        let size = CGSize(width: SparklineChartLayout.estimatedPillWidth(text), height: 18)
        let center = SparklineChartLayout.runOutPillCenter(
            beaconX: beaconX - plot.minX,
            pillWidth: size.width,
            pillHeight: size.height,
            plotWidth: plot.width,
            plotHeight: plot.height
        )
        Path { path in
            path.move(to: CGPoint(x: plot.minX + center.x + size.width / 2, y: plot.minY + center.y))
            path.addLine(to: CGPoint(x: beaconX, y: beaconY))
        }
        .stroke(coral, lineWidth: 1)
        .allowsHitTesting(false)

        pill(text: text, tint: coral)
            .position(x: plot.minX + center.x, y: plot.minY + center.y)
            .allowsHitTesting(false)
    }

    private func pill(text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold).monospacedDigit())
            .foregroundStyle(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .fixedSize()
            .background {
                Capsule()
                    .fill(cardBackground)
                    .overlay {
                        Capsule().fill(tint.opacity(0.16))
                    }
                    .overlay {
                        Capsule().strokeBorder(tint.opacity(0.45), lineWidth: 0.5)
                    }
            }
    }

    private var plotRect: CGRect? {
        guard let plotFrame = proxy.plotFrame else { return nil }
        return geometry[plotFrame]
    }

    private var liveSample: SparkSample? { samples.last }

    private var curveSide: SparklineCurveSide {
        SparklineChartLayout.curveSide(
            samples: samples.map { (date: $0.recordedAt, percent: $0.percent) },
            forecast: projection,
            cycleStart: cycleStart,
            cycleReset: cycleReset
        )
    }

    private func liveX(plot: CGRect) -> CGFloat {
        guard let liveSample else { return plot.midX }
        return xPosition(date: liveSample.recordedAt, plot: plot)
    }

    private func xPosition(date: Date, plot: CGRect) -> CGFloat {
        if let x = proxy.position(forX: date) {
            return plot.minX + x
        }
        guard let cycleStart, let cycleReset else { return plot.midX }
        let t = SparklineChartLayout.cycleFraction(date: date, start: cycleStart, reset: cycleReset)
        return plot.minX + CGFloat(t) * plot.width
    }

    private func yPosition(percent: Double, plot: CGRect) -> CGFloat {
        if let y = proxy.position(forY: percent) {
            return plot.minY + y
        }
        let clamped = min(100, max(0, percent))
        return plot.minY + CGFloat(1 - clamped / 100) * plot.height
    }

    private var selected: SparkSample? {
        guard let hoverDate else { return nil }
        return samples.min {
            abs($0.recordedAt.timeIntervalSince(hoverDate)) < abs($1.recordedAt.timeIntervalSince(hoverDate))
        }
    }

    private func tooltipX(_ sample: SparkSample, plot: CGRect) -> CGFloat {
        min(max(xPosition(date: sample.recordedAt, plot: plot), 64), max(geometry.size.width - 64, 64))
    }

    private func tooltip(_ sample: SparkSample) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(timestamp(sample.recordedAt))
            Text(ForecastDisplay.percentUsedText(sample.percent))
        }
        .font(.caption2.monospacedDigit())
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        .allowsHitTesting(false)
    }

    private func date(at location: CGPoint) -> Date? {
        let x: CGFloat
        if let plot = plotRect {
            x = location.x - plot.origin.x
            guard x >= 0, x <= plot.width else { return nil }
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

    private var cardBackground: Color {
        Color(nsColor: .windowBackgroundColor)
    }
}
