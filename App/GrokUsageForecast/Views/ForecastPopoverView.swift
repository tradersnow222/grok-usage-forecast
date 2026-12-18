import SwiftUI
import GrokUsageForecast

// User rule: SwiftUI-first menu bar popover. SF Rounded, tabular numerals, system materials.
struct ForecastPopoverView: View {
    @ObservedObject var model: UsageForecastModel
    @Environment(\.openURL) private var openURL
    @State private var showSettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            mainContent
            if let notice = currentNotice {
                noticeButton(notice)
            }
            footer
            if showSettings {
                PopoverSettingsSection(model: model)
            }
        }
        .padding(16)
        .frame(width: 340, alignment: .leading)
        .background(.regularMaterial)
        .animation(.easeInOut(duration: 0.18), value: showSettings)
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("Grok Usage")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            if model.isSignedIn {
                statusPill
            }
            Button {
                showSettings.toggle()
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Settings")
            .accessibilityLabel("Settings")
        }
    }

    private var statusPill: some View {
        let tint = PaceTint.color(for: model.paceBand)
        return Text(PopoverCopy.statusLabel(for: model.paceBand))
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.16), in: Capsule())
            .accessibilityLabel(PopoverCopy.statusLabel(for: model.paceBand))
    }

    @ViewBuilder
    private var mainContent: some View {
        if model.isSignedIn, let used = model.usagePercentValue {
            summaryCard(used)
            if model.sparkSamples.count >= 2 {
                SparklineView(
                    samples: model.sparkSamples,
                    bandColor: PaceTint.color(for: model.paceBand)
                )
            }
        } else if model.isSignedIn {
            Text("Syncing reset window...")
                .font(.title3)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func summaryCard(_ used: Double) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(usageHeading)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(ForecastDisplay.percentString(used))%")
                    .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
                Text("used")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityLabel(ForecastDisplay.percentUsedText(used))
            progressBar(used)
            if let windowRangeText {
                WindowPaceCaption(range: windowRangeText, elapsed: elapsedCaption)
            }
            if let calloutText {
                PaceCallout(text: calloutText, tint: bandColor)
            }
            HStack(alignment: .top, spacing: 12) {
                metricColumn(title: "Burn Rate", value: burnValue, detail: budgetDetail)
                metricColumn(title: "Resets", value: resetDayValue, detail: resetDetail)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func metricColumn(title: String, value: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            if let detail {
                Text(detail)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text(footerText)
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .monospacedDigit()
                .lineLimit(1)
            Spacer(minLength: 8)
            Button("Open Dashboard") {
                openURL(DashboardURL.preferredUsageURL)
            }
            .buttonStyle(.plain)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .help("Open grok.com/dashboard/usage")
            .accessibilityLabel("Open Dashboard")
            Button {
                model.refreshNow()
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .buttonStyle(.plain)
            .font(.caption)
            .foregroundStyle(.secondary)
            .help("Refresh Now")
            .accessibilityLabel("Refresh Now")
            .disabled(!model.isSignedIn)
        }
    }

    private func noticeButton(_ notice: PopoverNotice) -> some View {
        Button {
            switch notice {
            case .signIn:
                model.signIn()
            case .stalled, .failed:
                model.refreshNow()
            }
        } label: {
            Text(noticeTitle(notice))
                .font(.caption)
                .foregroundStyle(.secondary)
                .underline()
        }
        .buttonStyle(.plain)
    }

    private func noticeTitle(_ notice: PopoverNotice) -> String {
        switch notice {
        case .signIn:
            return "Sign in to load usage"
        case .stalled:
            return "Usage stalled. Try again"
        case .failed:
            return "Refresh failed. Try again"
        }
    }

    private var currentNotice: PopoverNotice? {
        PopoverCopy.notice(
            isSignedIn: model.isSignedIn,
            outcome: model.diagnostic.outcome,
            httpStatus: model.diagnostic.httpStatus
        )
    }

    private var bandColor: Color {
        PaceTint.color(for: model.paceBand)
    }

    @ViewBuilder
    private func progressBar(_ used: Double) -> some View {
        let bar = QuotaProgressBar(
            used: PopoverCopy.usedFraction(usagePercent: used),
            cycleElapsed: cycleTick,
            color: bandColor
        )
        if let help = paceHelp(used) {
            bar.help(help)
        } else {
            bar
        }
    }

    private func paceHelp(_ used: Double) -> String? {
        guard let cycle = model.cycle else { return nil }
        let elapsed = PopoverCopy.cycleElapsedFraction(now: Date(), start: cycle.start, reset: cycle.reset)
        return PopoverCopy.paceComparisonHelp(elapsedFraction: elapsed, usagePercent: used)
    }

    private var burnValue: String {
        guard let forecast = model.forecast else { return "Syncing" }
        return PopoverCopy.burnRateValue(
            burnPerDay: forecast.dailyBurnPercent,
            burnReady: forecast.burnReady,
            mode: model.burnRateMode
        )
    }

    private var budgetDetail: String? {
        guard let forecast = model.forecast else { return nil }
        return PopoverCopy.budgetRateLabel(perDay: forecast.safeDailyPacePercent, mode: model.burnRateMode)
    }

    private var calloutText: String? {
        guard let forecast = model.forecast else { return nil }
        return PopoverCopy.insightLine(
            runOutAt: forecast.runOutAt,
            band: forecast.band,
            percentLeft: forecast.percentLeft,
            reset: model.cycle?.reset
        )
    }

    private var elapsedCaption: String? {
        guard let fraction = cycleTick else { return nil }
        return PopoverCopy.weekElapsedCaption(elapsedFraction: fraction)
    }

    private var resetDayValue: String {
        guard let reset = model.cycle?.reset else { return "Syncing" }
        return PopoverCopy.resetWeekday(reset)
    }

    private var resetDetail: String? {
        guard model.cycle != nil else { return nil }
        guard let text = model.forecast?.resetCountdownText, !text.isEmpty else { return nil }
        return "\(text) left"
    }

    private var usageHeading: String {
        guard let cycle = model.cycle else { return PopoverCopy.usageHeading(isWeekly: false) }
        return PopoverCopy.usageHeading(isWeekly: CycleWindow.isWeekly(cycle))
    }

    private var windowRangeText: String? {
        guard let cycle = model.cycle else { return nil }
        return PopoverCopy.windowRange(start: cycle.start, reset: cycle.reset)
    }

    private var cycleTick: Double? {
        guard let cycle = model.cycle else { return nil }
        return PopoverCopy.cycleElapsedFraction(now: Date(), start: cycle.start, reset: cycle.reset)
    }

    private var footerText: String {
        if model.isRefreshing { return "Refreshing..." }
        if model.isBackingOff { return "Waiting to retry" }
        guard let lastUpdated = model.lastUpdated else { return "" }
        let time = lastUpdated.formatted(date: .omitted, time: .shortened)
        return "Updated \(time)"
    }
}
