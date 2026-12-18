import AppKit
import OSLog
import SwiftUI
import UniformTypeIdentifiers

// User rule: SwiftUI-first menu bar popover. SF Rounded, tabular numerals, system materials.
struct ForecastPopoverView: View {
    @ObservedObject var model: UsageForecastModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if model.isSignedIn {
                signedInContent
            } else {
                signedOutContent
            }
        }
        .padding(16)
        .frame(width: 320, alignment: .leading)
        .background(.regularMaterial)
    }

    @ViewBuilder
    private var signedOutContent: some View {
        Text("Sign in to load usage.")
            .font(.body)
            .fixedSize(horizontal: false, vertical: true)
        Button {
            model.signIn()
        } label: {
            Label("Sign In", systemImage: "person.crop.circle")
        }
        exportButton
    }

    @ViewBuilder
    private var signedInContent: some View {
        hero
        if model.sparkSamples.count >= 2 {
            SparklineView(samples: model.sparkSamples)
        }
        if model.showsDiagnostic {
            diagnostics
        }
        Divider()
        controls
    }

    @ViewBuilder
    private var hero: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let percent = model.percentLeftText {
                Text(percent)
                    .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                    .monospacedDigit()
                    .accessibilityAddTraits(.isHeader)
                if let pace = model.safePaceText {
                    Text(pace)
                        .font(.title3)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Text(model.resetLine)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Syncing reset window...")
                    .font(.title3)
                    .fixedSize(horizontal: false, vertical: true)
            }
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

    @ViewBuilder
    private var controls: some View {
        Button {
            model.refreshNow()
        } label: {
            Label("Refresh Now", systemImage: "arrow.clockwise")
        }

        Picker("Interval", selection: intervalBinding) {
            Text("1m").tag(60)
            Text("2m").tag(120)
            Text("5m").tag(300)
            Text("15m").tag(900)
        }
        .pickerStyle(.segmented)
        .accessibilityLabel("Refresh interval")

        Toggle("Compact", isOn: compactBinding)
            .font(.body)

        if let lastUpdated = model.lastUpdated {
            Text("Updated \(lastUpdated.formatted(date: .abbreviated, time: .shortened))")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        if model.isBackingOff {
            Text("Waiting to retry")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        HStack {
            exportButton
            Button {
                model.signOut()
            } label: {
                Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
            }
        }
    }

    private var exportButton: some View {
        Button {
            export()
        } label: {
            Label("Export", systemImage: "square.and.arrow.up")
        }
    }

    private var intervalBinding: Binding<Int> {
        Binding(
            get: { model.intervalRaw },
            set: { model.setIntervalRaw($0) }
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
