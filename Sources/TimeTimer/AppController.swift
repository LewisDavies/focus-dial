import AppKit
import TimeTimerCore

@MainActor
final class AppController {
    let store = SettingsStore()
    var settings: TimerSettings

    private var statusItem: NSStatusItem?
    private(set) var panel: FloatingPanel?
    private let defaultSize = CGSize(width: 300, height: 300)

    init() {
        settings = store.load()
    }

    func start() {
        setUpStatusItem()
        setUpPanel()
    }

    func persistSettings() {
        store.save(settings)
    }

    private func setUpPanel() {
        let origin = defaultPanelOrigin()
        let rect = NSRect(origin: origin, size: currentSize())
        let panel = FloatingPanel(contentRect: rect)

        // Placeholder content; replaced by the SwiftUI face in Task 8.
        let placeholder = NSView(frame: NSRect(origin: .zero, size: rect.size))
        placeholder.wantsLayer = true
        placeholder.layer?.backgroundColor = NSColor.systemRed.withAlphaComponent(0.4).cgColor
        placeholder.layer?.cornerRadius = rect.size.width / 2
        panel.contentView = placeholder

        self.panel = panel
        applyWindowSettings()
        panel.makeKeyAndOrderFront(nil)
    }

    private func currentSize() -> CGSize {
        if let f = settings.windowFrame {
            return CGSize(width: f.width, height: f.height)
        }
        return defaultSize
    }

    private func defaultPanelOrigin() -> CGPoint {
        if let f = settings.windowFrame {
            return CGPoint(x: f.x, y: f.y)
        }
        // Top-right-ish of the main screen.
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return CGPoint(x: visible.maxX - defaultSize.width - 40,
                       y: visible.maxY - defaultSize.height - 40)
    }

    func applyWindowSettings() {
        guard let panel else { return }
        panel.level = settings.alwaysOnTop ? .floating : .normal
        if settings.floatOverFullscreen {
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        } else {
            panel.collectionBehavior = [.managed]
        }
    }

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            // SF Symbol; falls back to a template circle if unavailable.
            button.image = NSImage(systemSymbolName: "timer", accessibilityDescription: "Time Timer")
            button.image?.isTemplate = true
        }
        // Minimal placeholder menu; replaced with the full menu in Task 10.
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Quit Time Timer",
                                action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }
}
