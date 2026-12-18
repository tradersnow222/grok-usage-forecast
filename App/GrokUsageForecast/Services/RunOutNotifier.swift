import Foundation
import GrokUsageForecast
import OSLog
import UserNotifications

struct RunOutNotifier {
    // User rule: OSLog for failures, without showing raw error text to the user.
    private let logger = Logger(subsystem: "grok-usage-forecast", category: "notifications")

    func notifyLikelyToRunOut(runOutAt: Date?) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            switch settings.authorizationStatus {
            case .notDetermined:
                center.requestAuthorization(options: [.alert, .sound]) { granted, error in
                    if error != nil {
                        self.logger.error("Notification authorization failed")
                    }
                    guard granted else { return }
                    self.post(runOutAt: runOutAt)
                }
            case .authorized, .provisional, .ephemeral:
                post(runOutAt: runOutAt)
            default:
                break
            }
        }
    }

    private func post(runOutAt: Date?) {
        let content = UNMutableNotificationContent()
        content.title = AppBranding.displayName
        content.body = body(runOutAt: runOutAt)
        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { error in
            if error != nil {
                logger.error("Could not post the usage notification")
            }
        }
    }

    private func body(runOutAt: Date?) -> String {
        guard let runOutAt else {
            return "Usage is likely to run out before reset."
        }
        let time = runOutAt.formatted(date: .abbreviated, time: .shortened)
        return "Usage is likely to run out before reset. Run-out time: \(time)."
    }
}
