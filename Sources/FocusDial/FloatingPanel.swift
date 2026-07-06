import AppKit

/// Borderless, transparent, floating panel. A non-activating panel so it
/// floats without stealing focus from the app you're working in, yet can
/// still become key (for spacebar/arrow keys) when clicked.
final class FloatingPanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(contentRect: contentRect,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)
        isFloatingPanel = true
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        // Window is moved by ⌘-drag (handled in the SwiftUI face), so plain
        // drags are free to set the timer. Background-drag moving stays off.
        isMovableByWindowBackground = false
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
