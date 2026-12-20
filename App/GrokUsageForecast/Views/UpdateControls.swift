import SwiftUI
import GrokUsageForecast

// User rule: reusable SwiftUI pieces stay in dedicated files under 300 lines.
struct UpdateAvailableRow: View {
    @ObservedObject var updates: UpdateController

    var body: some View {
        if updates.updateAvailable {
            Button {
                updates.checkForUpdates()
            } label: {
                Text(UpdateConfiguration.updateAvailableLabel(version: updates.availableVersion))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.16), in: Capsule())
            }
            .buttonStyle(.plain)
            .help("Install the available update")
            .accessibilityLabel(UpdateConfiguration.updateAvailableLabel(version: updates.availableVersion))
        }
    }
}

struct UpdateSettingsSection: View {
    @ObservedObject var updates: UpdateController

    var body: some View {
        Button("Check for Updates...") {
            updates.checkForUpdates()
        }
        .disabled(!updates.canCheckForUpdates)

        Toggle("Automatically install updates", isOn: automaticInstallBinding)
            .font(.body)
            .disabled(!updates.isUpdaterEnabled)
    }

    private var automaticInstallBinding: Binding<Bool> {
        Binding(
            get: { updates.automaticallyInstallsUpdates },
            set: { updates.setAutomaticallyInstallsUpdates($0) }
        )
    }
}
