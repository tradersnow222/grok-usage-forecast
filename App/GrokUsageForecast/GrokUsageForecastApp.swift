import AppKit
import SwiftUI

// User rule: SwiftUI-first app lifecycle with @StateObject for the view model.
@main
struct ForecastApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = UsageForecastModel()

    var body: some Scene {
        MenuBarExtra {
            ForecastPopoverView(model: model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}
