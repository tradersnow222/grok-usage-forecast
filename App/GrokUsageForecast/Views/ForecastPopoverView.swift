import AppKit
import OSLog
import SwiftUI
import UniformTypeIdentifiers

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
        Toggle("Desktop Widget", isOn: widgetBinding)
        exportButton
    }

    @ViewBuilder
    private var signedInContent: some View {
        if let forecast = model.forecast, let percent = model.heroPercentText {
            VStack(alignment: .leading, spacing: 4) {
                Text(percent)
                    .font(.largeTitle)
                    .monospacedDigit()
                Text(forecast.heroTitle)
                    .font(.title3)
                Text(forecast.projectedFinishText)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(forecast.resetCountdownText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if !model.sparkSamples.isEmpty {
                SparklineView(samples: model.sparkSamples)
            }
        } else {
            Text(model.widgetStatusLine)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
        if model.showsDiagnostic, model.forecast != nil {
            Text(model.diagnostic.statusLine)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if model.forecast == nil || model.showsDiagnostic {
            Button("Copy Debug Info") {
                copyDebug()
            }
        }
        controls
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

        if let lastUpdated = model.lastUpdated {
            Text("Updated \(lastUpdated.formatted(date: .abbreviated, time: .shortened))")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        if model.isBackingOff {
            Text("Waiting to retry")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        Toggle("Compact", isOn: compactBinding)
            .font(.body)
        Toggle("Desktop Widget", isOn: widgetBinding)
            .font(.body)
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

    private var widgetBinding: Binding<Bool> {
        Binding(
            get: { model.showsDesktopWidget },
            set: { model.setShowsDesktopWidget($0) }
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
