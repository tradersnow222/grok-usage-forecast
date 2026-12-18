import Foundation

// User rule: a protocol wrapper so unit tests stay fast and never touch macOS login items.
public protocol LoginItemRegistering: AnyObject {
    var isEnabled: Bool { get }
    func register() throws
    func unregister() throws
}

public struct LoginItemToggleState: Equatable, Sendable {
    public let isOn: Bool
    public let note: String?

    public init(isOn: Bool, note: String?) {
        self.isOn = isOn
        self.note = note
    }
}

/// Applies a Launch at Login change and reads the service status back.
/// A thrown register or unregister reverts the toggle to that status and returns a short note.
public enum LoginItemController {
    public static let failureNote = "Could not update Launch at Login."

    public static func apply(
        turningOn: Bool,
        to service: any LoginItemRegistering
    ) -> LoginItemToggleState {
        do {
            if turningOn {
                try service.register()
            } else {
                try service.unregister()
            }
            return LoginItemToggleState(isOn: service.isEnabled, note: nil)
        } catch {
            return LoginItemToggleState(isOn: service.isEnabled, note: failureNote)
        }
    }
}
