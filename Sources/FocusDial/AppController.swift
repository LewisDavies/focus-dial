import AppKit
import SwiftUI
import FocusDialCore

@MainActor
final class AppController {
    let store = SettingsStore()
    var settings: TimerSettings

    private var statusItem: NSStatusItem?
    private var menuBuilder: MenuBuilder?
    private(set) var panel: FloatingPanel?
    private let defaultSize = CGSize(width: 180, height: 180)
    private let alertPlayer = SystemSoundPlayer()
    private(set) var viewModel: TimerViewModel?
    private var moveStartOrigin: CGPoint?
    private var moveMouseStart: CGPoint?
    private var hotKey: GlobalHotKey?

    init() {
        settings = store.load()
    }

    func start() {
        setUpStatusItem()
        setUpPanel()
        // Reconcile the login-item checkmark with the real system state.
        settings.launchAtLogin = LoginItemManager.isEnabled
        persistSettings()
        viewModel?.updateSettings(settings)

        hotKey = GlobalHotKey { [weak self] in self?.toggleVisibility() }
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
            self?.moveMouseStart = NSEvent.mouseLocation
        }
        model.onMove = { [weak self] in
            guard let self, let panel = self.panel,
                  let startOrigin = self.moveStartOrigin,
                  let startMouse = self.moveMouseStart else { return }
            // Screen-space mouse deltas: NSEvent.mouseLocation and window origin
            // share the same (bottom-left, y-up) space, so add the delta directly.
            let mouse = NSEvent.mouseLocation
            let newOrigin = CGPoint(x: startOrigin.x + (mouse.x - startMouse.x),
                                    y: startOrigin.y + (mouse.y - startMouse.y))
            panel.setFrameOrigin(newOrigin)
        }
        model.onEndMove = { [weak self] in
            self?.moveStartOrigin = nil
            self?.captureFrame()
            self?.persistSettings()
        }
        alertPlayer.onBeep = { [weak model] in model?.pulseBell() }
        alertPlayer.soundName = settings.alertSound
        model.onToggleAlwaysOnTop = { [weak self] in self?.toggleAlwaysOnTop() }
        model.onToggleFloatOverFullscreen = { [weak self] in self?.toggleFloatOverFullscreen() }
        model.onToggleBeep = { [weak self] in self?.toggleBeep() }
        model.onResize = { [weak self] side in self?.resizePanel(to: side) }
        self.viewModel = model

        let host = NSHostingView(rootView: ClockFaceView(model: model))
        host.frame = NSRect(origin: .zero, size: rect.size)
        host.autoresizingMask = [.width, .height] // track window resizes
        panel.contentView = host

        applyWindowSettings()
        panel.makeKeyAndOrderFront(nil)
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

    // MARK: Actions (menus)

    func toggleAlwaysOnTop() {
        settings.alwaysOnTop.toggle()
        applyAll()
    }

    func toggleFloatOverFullscreen() {
        settings.floatOverFullscreen.toggle()
        applyAll()
    }

    func toggleBeep() {
        settings.beepEnabled.toggle()
        applyAll()
    }

    func setBeepCount(_ n: Int) {
        settings.beepCount = n
        applyAll()
    }

    func resizePanel(to side: CGFloat) {
        guard let panel else { return }
        let old = panel.frame
        // Keep the dial's center fixed so it grows/shrinks in place regardless
        // of which screen corner it's parked in.
        let center = CGPoint(x: old.midX, y: old.midY)
        var frame = NSRect(x: center.x - side / 2,
                           y: center.y - side / 2,
                           width: side, height: side)
        // Clamp within the visible screen so a larger size can't spill under the
        // menu bar or off an edge when the dial is parked in a corner.
        if let vf = (panel.screen ?? NSScreen.main)?.visibleFrame {
            frame.origin.x = min(max(frame.origin.x, vf.minX), vf.maxX - side)
            frame.origin.y = min(max(frame.origin.y, vf.minY), vf.maxY - side)
        }
        panel.setFrame(frame, display: true, animate: true)
        captureFrame()
        applyAll()
    }

    func toggleVisibility() {
        guard let panel else { return }
        if panel.isVisible { panel.orderOut(nil) }
        else { panel.makeKeyAndOrderFront(nil) }
    }

    func resetTimer() { viewModel?.reset() }

    func setAlertSound(_ name: String) {
        settings.alertSound = name
        alertPlayer.soundName = name
        applyAll()
        NSSound(named: name)?.play() // preview
    }

    func toggleLaunchAtLogin() {
        let desired = !settings.launchAtLogin
        LoginItemManager.setEnabled(desired)
        // Reconcile with the actual system state (may differ if registration failed).
        settings.launchAtLogin = LoginItemManager.isEnabled
        applyAll()
    }

    /// Persist settings, push them into the view model, and re-apply to the window.
    private func applyAll() {
        persistSettings()
        viewModel?.updateSettings(settings)
        applyWindowSettings()
    }

    private func setUpStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            // SF Symbol; falls back to a template circle if unavailable.
            button.image = NSImage(systemSymbolName: "timer", accessibilityDescription: "Focus Dial")
            button.image?.isTemplate = true
        }
        let builder = MenuBuilder(controller: self)
        item.menu = builder.makeMenu()
        menuBuilder = builder
        statusItem = item
    }
}
