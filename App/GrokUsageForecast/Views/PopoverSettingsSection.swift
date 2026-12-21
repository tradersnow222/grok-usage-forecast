import AppKit
import OSLog
import SwiftUI
import UniformTypeIdentifiers
import GrokUsageForecast

// User rule: reusable SwiftUI pieces, SF Symbols, semantic colors, under 300 lines.
struct PopoverSettingsSection: View {
    @ObservedObject var model: UsageForecastModel
    @ObservedObject var updates: UpdateController
    private let loginItems: any LoginItemRegistering
    private let onCollapse: () -> Void

    @State private var launchesAtLogin: Bool
    @State private var loginItemNote: String?

    init(
        model: UsageForecastModel,
        updates: UpdateController,
        loginItems: (any LoginItemRegistering)? = nil,
        onCollapse: @escaping () -> Void
    ) {
        self.model = model
        self.updates = updates
        let service = loginItems ?? SystemLoginItemService()
        self.loginItems = service
        self.onCollapse = onCollapse
        _launchesAtLogin = State(initialValue: service.isEnabled)
        _loginItemNote = State(initialValue: nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            settingsHeader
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

    private var settingsHeader: some View {
        Button(action: onCollapse) {
            HStack(spacing: 4) {
                Text(PopoverSettingsChrome.title)
                    .font(.caption.weight(.semibold))
                Image(systemName: PopoverSettingsChrome.collapseChevronSymbol)
                    .font(.caption2.weight(.semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PopoverSettingsChrome.collapseAccessibilityLabel)
        .accessibilityHint(PopoverSettingsChrome.collapseAccessibilityHint)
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
