import AppKit
import OSLog
import SwiftUI
import UniformTypeIdentifiers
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

struct PopoverSettingsSection: View {
    @ObservedObject var model: UsageForecastModel
    @ObservedObject var updates: UpdateController
    private let loginItems: any LoginItemRegistering

    @State private var launchesAtLogin: Bool
    @State private var loginItemNote: String?

    init(
        model: UsageForecastModel,
        updates: UpdateController,
        loginItems: (any LoginItemRegistering)? = nil
    ) {
        self.model = model
        self.updates = updates
        let service = loginItems ?? SystemLoginItemService()
        self.loginItems = service
        _launchesAtLogin = State(initialValue: service.isEnabled)
        _loginItemNote = State(initialValue: nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Text("Settings")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            intervalPicker
            burnPicker
            Toggle("Compact menu bar", isOn: compactBinding)
                .font(.body)
            Toggle("Launch at Login", isOn: launchAtLoginBinding)
                .font(.body)
            UpdateSettingsSection(updates: updates)
            if let loginItemNote {
                Text(loginItemNote)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button("Export JSON", action: export)
                Button("Sign Out") {
                    model.signOut()
                }
            }
            diagnostics
            Divider()
            HStack {
                Spacer(minLength: 0)
                Button("Quit") {
                    NSApplication.shared.terminate(nil)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .onAppear {
            launchesAtLogin = loginItems.isEnabled
        }
    }

    private var intervalPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Refresh Interval")
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker("Refresh Interval", selection: intervalBinding) {
                ForEach(RefreshInterval.allCases, id: \.rawValue) { interval in
                    Text(interval.segmentTitle).tag(interval.rawValue)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("Refresh interval")
        }
    }

    private var burnPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Burn Rate")
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker("Burn Rate", selection: burnBinding) {
                ForEach(BurnRateDisplayMode.allCases, id: \.self) { mode in
                    Text(mode.segmentTitle).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityLabel("Burn rate")
        }
    }

    private var diagnostics: some View {
        DisclosureGroup("Diagnostics") {
            VStack(alignment: .leading, spacing: 8) {
                Text(model.diagnostic.statusLine)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Copy Debug Info") {
                    copyDebug()
                }
            }
            .padding(.top, 4)
        }
        .font(.caption)
    }

    private var intervalBinding: Binding<Int> {
        Binding(
            get: { model.intervalRaw },
            set: { model.setIntervalRaw($0) }
        )
    }

    private var burnBinding: Binding<BurnRateDisplayMode> {
        Binding(
            get: { model.burnRateMode },
            set: { model.setBurnRateMode($0) }
        )
    }

    private var compactBinding: Binding<Bool> {
        Binding(
            get: { model.prefersCompact },
            set: { model.setPrefersCompact($0) }
        )
    }

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(
            get: { launchesAtLogin },
            set: { requested in
                let result = LoginItemController.apply(turningOn: requested, to: loginItems)
                launchesAtLogin = result.isOn
                loginItemNote = result.note
            }
        )
    }

    private func copyDebug() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(model.debugText, forType: .string)
    }

    private func export() {
        guard let data = model.exportPayload() else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "grok-usage-forecast.json"
        panel.title = "Export"
        panel.prompt = "Export"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            Logger(subsystem: "grok-usage-forecast", category: "export")
                .error("Could not write the export file")
        }
    }
}
