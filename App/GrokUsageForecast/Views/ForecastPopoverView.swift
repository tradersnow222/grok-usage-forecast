import SwiftUI
import GrokUsageForecast

// User rule: SwiftUI-first menu bar popover. SF Rounded, tabular numerals, system materials.
struct ForecastPopoverView: View {
    @ObservedObject var model: UsageForecastModel
    @ObservedObject var updates: UpdateController
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var colorScheme
    @State private var showSettings = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            UpdateAvailableBanner(updates: updates)
            mainContent
            if let notice = currentNotice {
                noticeButton(notice)
            }
            footer
            if showSettings {
                PopoverSettingsSection(model: model, updates: updates) {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        showSettings = PopoverSettingsChrome.visibilityAfterHeaderCollapse()
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 340, alignment: .leading)
        .background(.thickMaterial)
        .animation(.easeInOut(duration: 0.18), value: showSettings)
        .onAppear {
            updates.checkForUpdatesOnPopoverOpen()
        }
    }

    private var header: some View {
        let banner = UpdateBannerState.make(availableVersion: updates.availableUpdateVersion)
        return HStack(spacing: 8) {
            Text("Grok Usage")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.primary)
            Spacer(minLength: 8)
            if model.isSignedIn {
                statusPill
            }
            Button {
                showSettings.toggle()
            } label: {
                Image(systemName: "gearshape")
                    .overlay(alignment: .topTrailing) {
                        if banner.showGearBadge {
                            Circle()
                                .fill(Color.blue)
                                .frame(width: 7, height: 7)
                                .offset(x: 2, y: -2)
                                .accessibilityHidden(true)
                        }
                    }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Settings")
            .accessibilityLabel(banner.showGearBadge ? "Settings, update available" : "Settings")
        }
    }

    private var statusPill: some View {
        let tint = PaceTint.color(for: model.paceBand)
        return Text(PopoverCopy.statusLabel(for: model.paceBand))
            .font(.caption2.weight(.semibold))
            .foregroundStyle(colorScheme == .dark ? Color.primary : tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tint.opacity(0.24), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(tint.opacity(0.45), lineWidth: 0.5)
            )
            .accessibilityLabel(PopoverCopy.statusLabel(for: model.paceBand))
    }

    @ViewBuilder
    private var mainContent: some View {
        if model.isSignedIn, let used = model.usagePercentValue {
            summaryCard(used)
            if model.sparkSamples.count >= 2 {
                SparklineView(
                    samples: model.sparkSamples,
                    bandColor: PaceTint.color(for: model.paceBand),
                    cycleStart: model.cycle?.start,
                    cycleReset: model.cycle?.reset,
                    runOutAt: model.forecast?.runOutAt,
                    projectedPercentAtReset: model.forecast?.projectedPercentAtReset,
                    burnRateMode: model.burnRateMode
                )
            }
        } else if model.isSignedIn {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(WelcomeCopy.syncingUsage)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        } else {
            welcomeCard
        }
    }

    private var welcomeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(WelcomeCopy.title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
            Text(WelcomeCopy.subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(WelcomeCopy.bullets, id: \.text) { bullet in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: bullet.symbol)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(width: 18)
                            .accessibilityHidden(true)
                        Text(bullet.text)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Button {
                model.signIn()
            } label: {
                Text(WelcomeCopy.signInTitle)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func summaryCard(_ used: Double) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(ForecastDisplay.percentString(used))%")
                    .font(.system(size: 40, weight: .bold).monospacedDigit())
                Text("used")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityLabel(ForecastDisplay.percentUsedText(used))
            QuotaProgressBar(
                used: PopoverCopy.usedFraction(usagePercent: used),
                color: bandColor,
                expectedPace: PopoverCopy.expectedPaceFraction(
                    now: Date(),
                    start: model.cycle?.start,
                    reset: model.cycle?.reset
                )
            )
            if let callout {
                PaceCallout(headline: callout.headline, detail: callout.detail, tint: bandColor)
            }
            // User rule: center each equal-width column. Hairline matches the chart card stroke.
            HStack(alignment: .top, spacing: 16) {
                PaceStatCell(title: "BURN PACE", value: burnValue, detail: budgetDetail)
                PaceStatCell(title: "RESETS", value: resetDayValue, detail: resetDetail)
            }
            .overlay {
                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(width: 1)
                    .padding(.vertical, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text(footerText)
                .font(.caption2)
                .foregroundStyle(.secondary)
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
        let notice = PopoverCopy.notice(
            isSignedIn: model.isSignedIn,
            outcome: model.diagnostic.outcome,
            httpStatus: model.diagnostic.httpStatus
        )
        if notice == .signIn { return nil }
        return notice
    }

    private var bandColor: Color {
        PaceTint.color(for: model.paceBand)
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
        return PopoverCopy.paceDeltaLabel(
            burnPerDay: forecast.dailyBurnPercent,
            safePerDay: forecast.safeDailyPacePercent,
            burnReady: forecast.burnReady,
            mode: model.burnRateMode
        )
    }

    private var callout: ForecastCallout? {
        guard let forecast = model.forecast else { return nil }
        return PopoverCopy.forecastCallout(
            runOutAt: forecast.runOutAt,
            band: forecast.band,
            percentLeft: forecast.percentLeft,
            reset: model.cycle?.reset,
            now: Date(),
            mode: model.burnRateMode
        )
    }

    private var resetDayValue: String {
        guard let reset = model.cycle?.reset else { return "Syncing" }
        return PopoverCopy.weekdayComma(reset)
    }

    private var resetDetail: String? {
        guard model.cycle != nil else { return nil }
        guard let text = model.forecast?.resetCountdownText, !text.isEmpty else { return nil }
        return "\(text) left"
    }

    private var footerText: String {
        if model.isRefreshing { return "Refreshing..." }
        if model.isBackingOff { return "Waiting to retry" }
        guard let lastUpdated = model.lastUpdated else { return "" }
        let time = lastUpdated.formatted(date: .omitted, time: .shortened)
        return "Updated \(time)"
    }
}
