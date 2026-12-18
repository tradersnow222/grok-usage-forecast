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
    let cycleElapsed: Double?
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let fillWidth = width * CGFloat(min(max(used, 0), 1))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.10))
                    .frame(width: width, height: 6)
                if fillWidth > 0 {
                    Capsule()
                        .fill(color)
                        .frame(width: fillWidth, height: 6)
                }
                if let cycleElapsed {
                    tick(at: width * CGFloat(cycleElapsed), width: width)
                }
            }
            .frame(width: width, height: geometry.size.height, alignment: .center)
        }
        .frame(height: 12)
        .accessibilityLabel("Percent used")
    }

    private func tick(at x: CGFloat, width: CGFloat) -> some View {
        Rectangle()
            .fill(Color.primary.opacity(0.55))
            .frame(width: 1.5, height: 12)
            .offset(x: min(max(x - 0.75, 0), max(width - 1.5, 0)))
    }
}

struct PopoverSettingsSection: View {
    @ObservedObject var model: UsageForecastModel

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
            HStack {
                Button("Export JSON", action: export)
                Button("Sign Out") {
                    model.signOut()
                }
            }
            diagnostics
        }
    }

    private var intervalPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Refresh Interval")
                .font(.caption)
                .foregroundStyle(.secondary)
            Picker("Refresh Interval", selection: intervalBinding) {
                Text("1m").tag(60)
                Text("2m").tag(120)
                Text("5m").tag(300)
                Text("15m").tag(900)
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
