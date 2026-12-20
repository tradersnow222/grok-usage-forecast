import SwiftUI
import GrokUsageForecast

// User rule: reusable SwiftUI pieces stay in dedicated files under 300 lines.
struct UpdateAvailableBanner: View {
    @ObservedObject var updates: UpdateController

    var body: some View {
        let state = UpdateBannerState.make(availableVersion: updates.availableUpdateVersion)
        if state.isVisible {
            HStack(spacing: 10) {
                Image(systemName: "arrow.down.circle.fill")
                    .font(.body)
                    .foregroundStyle(Color.blue)
                    .accessibilityHidden(true)
                Text(state.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Button(state.actionLabel) {
                    updates.installAvailableUpdate()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(.blue)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.blue.opacity(0.16), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.blue.opacity(0.35), lineWidth: 0.5)
            )
            .help("Install the available update")
            .accessibilityElement(children: .combine)
            .accessibilityLabel(state.title)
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
