import GrokUsageForecast
import SwiftUI

struct MenuBarLabel: View {
    @ObservedObject var model: UsageForecastModel

    var body: some View {
        HStack(spacing: 4) {
            if model.isSignedIn {
                if let band = model.paceBand {
                    Image(systemName: "circle.fill")
                        .font(.system(size: 6))
                        .foregroundStyle(Self.color(for: band))
                        .accessibilityHidden(true)
                }
            } else {
                Image(systemName: MenuBarCopy.signedOutSymbol)
                    .font(.system(size: 14, weight: .medium))
                    .accessibilityHidden(true)
            }
            Text(model.menuText)
                .font(.caption)
        }
        .accessibilityLabel(model.tooltip)
        .help(model.tooltip)
    }

    // User rule: SF Symbols, dynamic type, and semantic colors so dark mode stays readable.
    private static func color(for band: PaceBand) -> Color {
        switch band {
        case .onTrack:
            return Color.green.opacity(0.85)
        case .tightPace:
            return Color(red: 0.86, green: 0.57, blue: 0.16).opacity(0.9)
        case .likelyToRunOut:
            return Color.red.opacity(0.85)
        }
    }
}
