import AppKit
import WebKit

final class SignInPresenter: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    func attach(_ webView: WKWebView) {
        let window = makeWindow()
        window.contentView = webView
        self.window = window
    }

    func show() {
        guard let window else { return }
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        window?.orderOut(nil)
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        sender.orderOut(nil)
        return false
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 720),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Grok Usage Forecast"
        window.isReleasedWhenClosed = false
        window.delegate = self
        return window
    }
}
