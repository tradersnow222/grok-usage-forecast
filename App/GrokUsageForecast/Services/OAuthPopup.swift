import AppKit
import WebKit

// KISS: one child window so OAuth can keep window.opener.
final class OAuthPopup: NSObject, NSWindowDelegate {
    let webView: WKWebView
    let window: NSWindow
    var onClose: ((WKWebView) -> Void)?

    init(configuration: WKWebViewConfiguration, features: WKWindowFeatures) {
        let width = CGFloat(features.width?.doubleValue ?? 480)
        let height = CGFloat(features.height?.doubleValue ?? 640)
        let webView = WKWebView(
            frame: NSRect(x: 0, y: 0, width: width, height: height),
            configuration: configuration
        )
        webView.focusRingType = .none
        webView.allowsBackForwardNavigationGestures = true
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: max(width, 360), height: max(height, 520)),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Sign In"
        window.isReleasedWhenClosed = false
        window.contentView = webView
        self.webView = webView
        self.window = window
        super.init()
        window.delegate = self
    }

    func show() {
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(webView)
    }

    func windowWillClose(_ notification: Notification) {
        let callback = onClose
        onClose = nil
        callback?(webView)
    }
}
