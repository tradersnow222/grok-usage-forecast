import Foundation

// User rule: pure update banner copy stays out of the view so swift test can cover it.
public struct UpdateBannerState: Equatable, Sendable {
    public let isVisible: Bool
    public let title: String
    public let actionLabel: String
    public let showGearBadge: Bool

    public static func make(availableVersion: String?) -> UpdateBannerState {
        let trimmedVersion = availableVersion?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmedVersion.isEmpty else {
            return UpdateBannerState(
                isVisible: false,
                title: "",
                actionLabel: "Update",
                showGearBadge: false
            )
        }
        return UpdateBannerState(
            isVisible: true,
            title: "Update available (\(formattedVersion(trimmedVersion)))",
            actionLabel: "Update",
            showGearBadge: true
        )
    }

    public static func formattedVersion(_ version: String) -> String {
        let trimmedVersion = version.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedVersion.lowercased().hasPrefix("v") {
            return trimmedVersion
        }
        return "v\(trimmedVersion)"
    }
}
