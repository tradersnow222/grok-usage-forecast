import AppKit
import SwiftUI
import GrokUsageForecast

// User rule: reusable SwiftUI pieces, SF Symbols, semantic colors, under 300 lines.
enum PaceTint {
    static func color(for band: PaceBand?) -> Color {
        switch band {
        case .onTrack:
            return .green
        case .tightPace:
            return .orange
        case .likelyToRunOut:
            return .red
        case nil:
            return .secondary
        }
    }
}

struct QuotaProgressBar: View {
    let used: Double
    let color: Color
    var expectedPace: Double? = nil

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let fillWidth = width * CGFloat(min(max(used, 0), 1))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.12))
                    .frame(height: 8)
                if fillWidth > 0 {
                    Capsule()
                        .fill(color)
                        .frame(width: fillWidth, height: 8)
                }
                if let expectedPace {
                    let x = width * CGFloat(min(max(expectedPace, 0), 1))
                    Rectangle()
                        .fill(Color(nsColor: .windowBackgroundColor).opacity(0.5))
                        .frame(width: 3.5, height: 14)
                        .position(x: x, y: 7)
                    Rectangle()
                        .fill(Color.primary.opacity(0.85))
                        .frame(width: 1.5, height: 12)
                        .position(x: x, y: 7)
                }
            }
        }
        .frame(height: 14)
        .accessibilityLabel("Percent used")
    }
}

struct PaceCallout: View {
    let headline: String
    var detail: String?
    let tint: Color

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)
                .padding(.top, 5)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(headline)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(tint.opacity(0.28), lineWidth: 0.5)
        )
        .accessibilityElement(children: .combine)
    }
}

struct PaceStatCell: View {
    let title: String
    let value: String
    let detail: String?

    var body: some View {
        VStack(alignment: .center, spacing: 3) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
                .lineLimit(1)
                .multilineTextAlignment(.center)
            Text(value)
                .font(.body.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: true, vertical: false)
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .frame(maxWidth: .infinity)
    }
}
