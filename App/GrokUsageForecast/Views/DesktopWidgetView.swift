import SwiftUI

// KISS: one compact card. The window around it stays borderless.
struct DesktopWidgetView: View {
    @ObservedObject var model: UsageForecastModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Grok")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Circle()
                    .fill(bandColor)
                    .frame(width: 8, height: 8)
                    .accessibilityLabel(bandName)
            }
            if let forecast = model.forecast, let percent = model.heroPercentText {
                Text(percent)
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text(forecast.heroTitle)
                    .font(.headline)
                Text(forecast.projectedFinishText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(forecast.resetCountdownText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if !model.sparkSamples.isEmpty {
                    SparklineView(samples: model.sparkSamples, height: 36)
                }
            } else {
                Text(model.widgetStatusLine)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let lastUpdated = model.lastUpdated {
                Text("Updated \(lastUpdated.formatted(date: .omitted, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(14)
        .frame(width: 280, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        )
    }

    private var bandColor: Color {
        switch model.paceBand {
        case .onTrack:
            return .green
        case .tightPace:
            return .orange
        case .likelyToRunOut:
            return .red
        case nil:
            return Color.secondary
        }
    }

    private var bandName: String {
        switch model.paceBand {
        case .onTrack:
            return "On track"
        case .tightPace:
            return "Tight pace"
        case .likelyToRunOut:
            return "Likely to run out"
        case nil:
            return "No pace yet"
        }
    }
}
