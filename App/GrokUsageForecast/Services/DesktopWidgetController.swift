import AppKit
import GrokUsageForecast
import SwiftUI

// KISS: a borderless desktop window. No WidgetKit extension.
final class DesktopWidgetWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class WidgetHostingView: NSHostingView<DesktopWidgetView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

final class DesktopWidgetController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var preferences: AppPreferences
    private let size = NSSize(width: 280, height: 280)

    init(preferences: AppPreferences = AppPreferences()) {
        self.preferences = preferences
    }

    func sync(visible: Bool, model: UsageForecastModel) {
        guard visible else {
            window?.orderOut(nil)
            return
        }
        let window = ensureWindow(model: model)
        if !window.isVisible {
            place(window)
        }
        window.orderFrontRegardless()
    }

    func windowDidMove(_ notification: Notification) {
        guard let origin = window?.frame.origin else { return }
        preferences.widgetOriginX = origin.x
        preferences.widgetOriginY = origin.y
    }

    private func ensureWindow(model: UsageForecastModel) -> NSWindow {
        if let window { return window }
        let host = WidgetHostingView(rootView: DesktopWidgetView(model: model))
        let window = DesktopWidgetWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.isMovableByWindowBackground = true
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.delegate = self
        self.window = window
        return window
    }

    private func place(_ window: NSWindow) {
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = WidgetPlacement.origin(
            savedX: preferences.widgetOriginX,
            savedY: preferences.widgetOriginY,
            width: window.frame.width,
            height: window.frame.height,
            visibleX: visible.minX,
            visibleY: visible.minY,
            visibleWidth: visible.width,
            visibleHeight: visible.height
        )
        window.setFrameOrigin(NSPoint(x: origin.x, y: origin.y))
    }
}
