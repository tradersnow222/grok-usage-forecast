import SwiftUI

struct SparkSample: Identifiable {
    let id: Double
    let percent: Double
}

struct SparklineView: View {
    let samples: [SparkSample]
    var height: CGFloat = 56

    var body: some View {
        GeometryReader { geometry in
            sparkline(in: geometry.size)
                .stroke(
                    Color.primary.opacity(0.85),
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                )
        }
        .frame(height: height)
        .accessibilityLabel("Usage this cycle")
    }

    private func sparkline(in size: CGSize) -> Path {
        let values = samples.map(\.percent)
        guard !values.isEmpty else { return Path() }
        let minValue = min(0, values.min() ?? 0)
        let maxValue = max(100, values.max() ?? 100)
        let span = max(maxValue - minValue, 0.001)
        func point(at index: Int) -> CGPoint {
            let x: CGFloat
            if values.count == 1 {
                x = size.width / 2
            } else {
                x = size.width * CGFloat(index) / CGFloat(values.count - 1)
            }
            let yRatio = (values[index] - minValue) / span
            let y = size.height - (CGFloat(yRatio) * (size.height - 4)) - 2
            return CGPoint(x: x, y: y)
        }
        var path = Path()
        if values.count == 1 {
            let center = point(at: 0)
            path.addEllipse(in: CGRect(x: center.x - 2, y: center.y - 2, width: 4, height: 4))
            return path
        }
        path.move(to: point(at: 0))
        for index in values.indices.dropFirst() {
            path.addLine(to: point(at: index))
        }
        return path
    }
}
