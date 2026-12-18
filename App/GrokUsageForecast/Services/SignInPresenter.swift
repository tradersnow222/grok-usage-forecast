import AppKit
import GrokUsageForecast
import WebKit

// KISS: a normal foreground window while signing in, then back to a menu bar app.
// Do not create or order an NSWindow inside attach. That runs during SwiftUI init.
final class SignInPresenter: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private weak var webView: WKWebView?
    private var didPromote = false
    private var isPresenting = false
    private var isParked = false
    // Called whenever the sign-in window closes, so open OAuth popups close too.
    var onClose: (() -> Void)?

    func attach(_ webView: WKWebView) {
        self.webView = webView
    }

    func show() {
        let window = ensureWindow()
        isPresenting = true
        isParked = false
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
        isPresenting = false
        park()
        restorePolicy()
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        onClose?()
        isPresenting = false
        park()
        restorePolicy()
        return false
    }

    /// Next main-queue turn, after SwiftUI init and layout. Also used when a background load starts.
    func schedulePark() {
        DispatchQueue.main.async { [weak self] in
            self?.park()
        }
    }

    /// Off-screen plain NSWindow with only the WKWebView.
    /// orderOut suspends hidden loads. orderBack keeps them running and does not take focus.
    /// No-op while the sign-in window is visible.
    private func park() {
        let action = SignInParking.decision(
            isPresenting: isPresenting,
            isParked: isParked,
            hasWebView: webView != nil
        )
        guard action == .parkOffscreen else { return }
        let window = ensureWindow()
        window.ignoresMouseEvents = true
        window.alphaValue = 0
        window.setFrame(NSRect(x: -3200, y: -3200, width: 960, height: 720), display: false)
        window.orderBack(nil)
        isParked = true
    }

    private func ensureWindow() -> NSWindow {
        if let window {
            return window
        }
        let window = makeWindow()
        window.contentView = webView
        window.initialFirstResponder = webView
        self.window = window
        return window
    }

    private func restorePolicy() {
        guard didPromote else { return }
        didPromote = false
        NSApp.setActivationPolicy(.accessory)
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: -3200, y: -3200, width: 960, height: 720),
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
