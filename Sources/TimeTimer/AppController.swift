import AppKit
import SwiftUI
import TimeTimerCore

@MainActor
final class AppController {
    let store = SettingsStore()
    var settings: TimerSettings

    private var statusItem: NSStatusItem?
    private(set) var panel: FloatingPanel?
    private let defaultSize = CGSize(width: 180, height: 180)
    private let alertPlayer = BeepPlayer()
    private(set) var viewModel: TimerViewModel?
    private var moveStartOrigin: CGPoint?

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

        self.panel = panel

        let model = TimerViewModel(store: store, settings: settings, alert: alertPlayer)
        model.onSettingsChanged = { [weak self] new in
            guard let self else { return }
            self.settings = new
            self.persistSettings()
            self.applyWindowSettings()
        }
        model.onBeginMove = { [weak self] in
            self?.moveStartOrigin = self?.panel?.frame.origin
        }
        model.onMove = { [weak self] translation in
            guard let self, let panel = self.panel, let start = self.moveStartOrigin else { return }
            // SwiftUI translation is y-down; AppKit origin is bottom-left.
            panel.setFrameOrigin(CGPoint(x: start.x + translation.width,
                                         y: start.y - translation.height))
        }
        model.onEndMove = { [weak self] in
            self?.moveStartOrigin = nil
            self?.captureFrame()
            self?.persistSettings()
        }
        alertPlayer.onBeep = { [weak model] in model?.pulseBell() }
        self.viewModel = model

        let host = NSHostingView(rootView: ClockFaceView(model: model))
        host.frame = NSRect(origin: .zero, size: rect.size)
        panel.contentView = host

        applyWindowSettings()
        panel.makeKeyAndOrderFront(nil)

        NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.captureFrame()
                self?.persistSettings()
            }
        }
    }

    private func captureFrame() {
        guard let panel else { return }
        let f = panel.frame
        settings.windowFrame = FrameRect(x: f.origin.x, y: f.origin.y,
                                         width: f.size.width, height: f.size.height)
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
