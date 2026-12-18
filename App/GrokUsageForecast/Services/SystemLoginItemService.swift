import Foundation
import GrokUsageForecast
import ServiceManagement

// User rule: SMAppService is the source of truth. Do not mirror it in UserDefaults.
// The protocol lives in the package so tests never call the real login item API.
final class SystemLoginItemService: LoginItemRegistering {
    var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    func register() throws {
        try SMAppService.mainApp.register()
    }

    func unregister() throws {
        try SMAppService.mainApp.unregister()
    }
}
