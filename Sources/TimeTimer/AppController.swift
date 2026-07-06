import AppKit
import TimeTimerCore

@MainActor
final class AppController {
    let store = SettingsStore()
    var settings: TimerSettings

    private var statusItem: NSStatusItem?

    init() {
        settings = store.load()
    }

    func start() {
        setUpStatusItem()
    }

    func persistSettings() {
        store.save(settings)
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
