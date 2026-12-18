import SwiftUI
import WidgetKit

// User rule: SwiftUI, SF Rounded, tabular numerals, system materials. No fake window chrome.
struct ForecastWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ForecastWidgetEntry

    private var snapshot: WidgetForecastSnapshot { entry.snapshot }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .containerBackground(.fill.tertiary, for: .widget)
    }

    @ViewBuilder
    private var content: some View {
        switch snapshot.state {
        case WidgetForecastSnapshot.stateSignedOut:
            signedOut
        case WidgetForecastSnapshot.stateReady:
            ready
        default:
            syncing
        }
    }

    @ViewBuilder
    private var ready: some View {
        if family == .systemMedium {
            medium
        } else {
            small
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            percentHero(.title2)
            paceBand
            if let line = rateLine {
                Text(line)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            resetLabel
        }
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                percentHero(.title)
                Spacer(minLength: 8)
                paceBand
            }
            if let line = rateLine {
                Text(line)
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            if let projection = projectionText {
                Text(projection)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            if showsSeparateRunOut, let runOut = snapshot.runOutText {
                Text("Runs out \(runOut)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            if !snapshot.sparkline.isEmpty {
                WidgetSparkline(samples: snapshot.sparkline)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                resetLabel
                Spacer(minLength: 8)
                if let updated = snapshot.updatedAt {
                    Text("Updated \(updated.formatted(date: .omitted, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
            }
        }
    }

    private var syncing: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let used = usedPercent {
                Text(ForecastDisplay.percentUsedText(used))
                    .font(.system(.title2, design: .rounded).weight(.semibold))
                    .monospacedDigit()
            } else {
                Text(AppBranding.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Text("Syncing reset window...")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private var signedOut: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(AppBranding.displayName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text("Sign in to load usage.")
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func percentHero(_ style: Font.TextStyle) -> some View {
        Text(usedPercent.map(ForecastDisplay.percentUsedText) ?? "Syncing reset window...")
            .font(.system(style, design: .rounded).weight(.semibold))
            .monospacedDigit()
            .lineLimit(2)
            .minimumScaleFactor(0.6)
            .accessibilityAddTraits(.isHeader)
    }

    private var paceBand: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(bandColor)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(bandTitle)
                .font(.caption.weight(.semibold))
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(bandTitle)
    }

    private var resetLabel: some View {
        Text(resetCopy)
            .font(.caption)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .lineLimit(2)
            .minimumScaleFactor(0.8)
    }

    private var resetCopy: String {
        guard snapshot.cycleKnown, let reset = snapshot.resetText, !reset.isEmpty else {
            return "Syncing reset window..."
        }
        return reset
    }

    private var projectionText: String? {
        guard snapshot.cycleKnown, let projected = snapshot.projectedEndPercent else { return nil }
        var line = "Projected \(ForecastDisplay.percentString(projected))% at reset"
        if let confidence = snapshot.confidence, !confidence.isEmpty {
            line += " · \(ForecastDisplay.confidenceText(confidence))"
        }
        if let lower = snapshot.lowerBoundPercent, let upper = snapshot.upperBoundPercent {
            let low = ForecastDisplay.percentString(lower)
            let high = ForecastDisplay.percentString(upper)
            line += " · \(low)% to \(high)%"
        }
        return line
    }

    private var usedPercent: Double? {
        ForecastDisplay.usedPercent(usagePercent: snapshot.percentUsed, percentLeft: snapshot.percentLeft)
    }

    private var burnMode: BurnRateDisplayMode {
        BurnRateDisplayMode(rawValue: snapshot.burnRateMode) ?? .perDay
    }

    private var rateLine: String? {
        guard snapshot.state == WidgetForecastSnapshot.stateReady else { return nil }
        switch burnMode {
        case .runOut:
            if let runOut = snapshot.runOutText, snapshot.cycleKnown, !runOut.isEmpty {
                return "Runs out \(runOut)"
            }
            return bandTitle == "On Track" ? "On track" : bandTitle
        case .perDay, .perHour:
            if snapshot.burnReady, let burn = snapshot.dailyBurnPercent,
               let phrase = ForecastDisplay.burningPhrase(burnPerDay: burn, mode: burnMode) {
                return phrase
            }
            return bandTitle == "On Track" ? "On track" : bandTitle
        }
    }

    private var showsSeparateRunOut: Bool {
        snapshot.cycleKnown && burnMode != .runOut
    }

    private var bandTitle: String {
        ForecastDisplay.paceBandTitle(snapshot.paceBand)
    }

    private var bandColor: Color {
        switch snapshot.paceBand {
        case "safe":
            return .green
        case "watch":
            return .orange
        case "hot":
            return .red
        default:
            return Color.secondary
        }
    }
}

private struct WidgetSparkline: View {
    let samples: [Double]

    var body: some View {
        GeometryReader { geometry in
            path(in: geometry.size)
                .stroke(
                    Color.primary.opacity(0.85),
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
                )
        }
        .frame(height: 28)
        .accessibilityLabel("Usage this cycle")
    }

    private func path(in size: CGSize) -> Path {
        guard !samples.isEmpty else { return Path() }
        let minValue = min(0, samples.min() ?? 0)
        let maxValue = max(100, samples.max() ?? 100)
        let span = max(maxValue - minValue, 0.001)
        func point(at index: Int) -> CGPoint {
            let x: CGFloat
            if samples.count == 1 {
                x = size.width / 2
            } else {
                x = size.width * CGFloat(index) / CGFloat(samples.count - 1)
            }
            let yRatio = (samples[index] - minValue) / span
            let y = size.height - (CGFloat(yRatio) * (size.height - 4)) - 2
            return CGPoint(x: x, y: y)
        }
        var path = Path()
        if samples.count == 1 {
            let center = point(at: 0)
            path.addEllipse(in: CGRect(x: center.x - 2, y: center.y - 2, width: 4, height: 4))
            return path
        }
        path.move(to: point(at: 0))
        for index in samples.indices.dropFirst() {
            path.addLine(to: point(at: index))
        }
        return path
    }
}
