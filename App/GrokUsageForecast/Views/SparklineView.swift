import GrokUsageForecast
import SwiftUI

struct SparkSample: Identifiable {
    let id: Double
    let percent: Double
}

// User rule: SwiftUI, SF Symbols, semantic colors, one view per file under 300 lines.
struct SparklineView: View {
    let samples: [SparkSample]
    var bandColor: Color = .green
    var height: CGFloat = 56

    var body: some View {
        if samples.count >= 2 {
            chartBlock
        }
    }

    private var chartBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            chart
                .frame(height: height)
            HStack {
                Text(caption(samples[0].percent))
                Spacer(minLength: 8)
                Text(caption(samples[samples.count - 1].percent))
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
            .monospacedDigit()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var chart: some View {
        GeometryReader { geometry in
            let drawn = points(in: geometry.size)
            ZStack {
                fillPath(drawn, height: geometry.size.height)
                    .fill(
                        LinearGradient(
                            colors: [bandColor.opacity(0.24), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                curve(drawn)
                    .stroke(
                        bandColor,
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
                    )
                if let last = drawn.last {
                    Circle()
                        .fill(bandColor.opacity(0.25))
                        .frame(width: 10, height: 10)
                        .position(last)
                    Circle()
                        .fill(bandColor)
                        .frame(width: 6, height: 6)
                        .position(last)
                }
            }
        }
    }

    private var accessibilityText: String {
        let start = caption(samples[0].percent)
        let latest = caption(samples[samples.count - 1].percent)
        return "Usage this cycle, from \(start) to \(latest)"
    }

    private func caption(_ value: Double) -> String {
        "\(ForecastDisplay.percentString(value))%"
    }

    private func points(in size: CGSize) -> [CGPoint] {
        let values = samples.map(\.percent)
        let low = values.min() ?? 0
        let high = values.max() ?? 0
        let span = high - low
        let flat = span < 0.001
        let inset: CGFloat = 6
        return values.enumerated().map { index, value in
            let x: CGFloat
            if values.count == 1 {
                x = size.width / 2
            } else {
                x = size.width * CGFloat(index) / CGFloat(values.count - 1)
            }
            let y: CGFloat
            if flat {
                y = size.height / 2
            } else {
                let ratio = (value - low) / span
                y = inset + (1 - CGFloat(ratio)) * (size.height - inset * 2)
            }
            return CGPoint(x: x, y: y)
        }
    }

    private func curve(_ points: [CGPoint]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        guard points.count > 1 else { return path }
        if points.count == 2 {
            path.addLine(to: points[1])
            return path
        }
        for index in 0..<(points.count - 1) {
            let p0 = points[max(index - 1, 0)]
            let p1 = points[index]
            let p2 = points[index + 1]
            let p3 = points[min(index + 2, points.count - 1)]
            let control1 = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
            let control2 = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
            path.addCurve(to: p2, control1: control1, control2: control2)
        }
        return path
    }

    private func fillPath(_ points: [CGPoint], height: CGFloat) -> Path {
        var path = curve(points)
        guard let first = points.first, let last = points.last else { return path }
        path.addLine(to: CGPoint(x: last.x, y: height))
        path.addLine(to: CGPoint(x: first.x, y: height))
        path.closeSubpath()
        return path
    }
}
