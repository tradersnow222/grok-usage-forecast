import AppKit
import GrokUsageForecast
import WebKit

// KISS: a normal foreground window while signing in, then back to a menu bar app.
final class SignInPresenter: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private weak var webView: WKWebView?
    private var didPromote = false
    // Called whenever the sign-in window closes, so open OAuth popups close too.
    var onClose: (() -> Void)?

    func attach(_ webView: WKWebView) {
        let window = makeWindow()
        window.contentView = webView
        window.initialFirstResponder = webView
        self.window = window
        self.webView = webView
        // Keep the web view in an ordered window so background redirects are not suspended.
        park()
    }

    func show() {
        guard let window else { return }
        installEditMenu()
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
            didPromote = true
        }
        window.ignoresMouseEvents = false
        window.alphaValue = 1
        window.setContentSize(NSSize(width: 960, height: 720))
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if let webView {
            window.makeFirstResponder(webView)
        }
    }

    func close() {
        onClose?()
        park()
        restorePolicy()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        onClose?()
        park()
        restorePolicy()
        return false
    }

    /// Ordered in, off screen, full size. orderOut suspends the hidden WKWebView and stalls SSO redirects.
    private func park() {
        guard let window else { return }
        window.ignoresMouseEvents = true
        window.alphaValue = 0
        window.setFrame(NSRect(x: -3200, y: -3200, width: 960, height: 720), display: false)
        window.orderFrontRegardless()
    }

    private func restorePolicy() {
        guard didPromote else { return }
        didPromote = false
        NSApp.setActivationPolicy(.accessory)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 960, height: 720),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = AppBranding.displayName
        window.isReleasedWhenClosed = false
        window.delegate = self
        return window
    }

    private func installEditMenu() {
        let main = NSApp.mainMenu ?? NSMenu()
        if NSApp.mainMenu == nil {
            NSApp.mainMenu = main
        }
        if main.items.contains(where: { $0.title == "Edit" || $0.submenu?.title == "Edit" }) {
            return
        }
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let item = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        item.submenu = edit
        main.addItem(item)
    }
}
