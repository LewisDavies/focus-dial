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
    private let defaultFaceWidth: CGFloat = 180
    private var faceWidth: CGFloat = 180
    private var captionShown = false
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
        let rect = initialFrame()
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
        model.onWantsCaption = { [weak self] show in self?.setCaptionVisible(show) }
        model.onBeginEdit = { [weak self] in self?.panel?.makeKeyAndOrderFront(nil) }
        self.viewModel = model

        let host = FirstMouseHostingView(rootView: TimerRootView(model: model))
        host.frame = NSRect(origin: .zero, size: rect.size)
        host.autoresizingMask = [.width, .height] // track window resizes
        panel.contentView = host

        applyWindowSettings()
        panel.makeKeyAndOrderFront(nil)

        // Clicking away from the window (it resigns key) ends label editing.
        NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.viewModel?.endEditing() }
        }
    }

    private func captureFrame() {
        guard let panel else { return }
        let f = panel.frame
        settings.windowFrame = FrameRect(x: f.origin.x, y: f.origin.y,
                                         width: f.size.width, height: f.size.height)
    }

    // Window width always equals the face width; height adds a caption band when
    // a label is shown.
    private func captionHeight(for width: CGFloat) -> CGFloat { width * 0.08 }

    private func windowSize(faceWidth w: CGFloat, caption: Bool) -> CGSize {
        CGSize(width: w, height: caption ? w + captionHeight(for: w) : w)
    }

    /// Initial window frame from persisted state. Face width comes from the stored
    /// frame width, and the height is recomputed from the current caption state so
    /// an old (square, or differently-captioned) saved frame never squashes the
    /// dial. The dial's top edge is kept where it was stored.
    private func initialFrame() -> NSRect {
        faceWidth = settings.windowFrame?.width ?? defaultFaceWidth
        captionShown = !settings.label.isEmpty
        let size = windowSize(faceWidth: faceWidth, caption: captionShown)
        if let f = settings.windowFrame {
            let storedTop = f.y + f.height
            return NSRect(x: f.x, y: storedTop - size.height, width: size.width, height: size.height)
        }
        let visible = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSRect(x: visible.maxX - size.width - 40,
                      y: visible.maxY - size.height - 40,
                      width: size.width, height: size.height)
    }

    /// Grow/shrink the window as the label caption appears/disappears, keeping the
    /// dial's top edge fixed so it doesn't jump.
    private func setCaptionVisible(_ show: Bool) {
        guard let panel, show != captionShown else { return }
        captionShown = show
        if show {
            // Grow first so the caption has room to fade into.
            applyCaptionFrame(on: panel)
        } else {
            // Let the caption fade out before shrinking, otherwise the window's
            // bottom edge clips it mid-fade.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, let panel = self.panel, !self.captionShown else { return }
                    self.applyCaptionFrame(on: panel)
                }
            }
        }
    }

    private func applyCaptionFrame(on panel: FloatingPanel) {
        let old = panel.frame
        let newHeight = windowSize(faceWidth: faceWidth, caption: captionShown).height
        let top = old.origin.y + old.height // keep the dial's top edge fixed
        var frame = NSRect(x: old.origin.x, y: top - newHeight,
                           width: old.size.width, height: newHeight)
        clampToScreen(&frame, on: panel)
        panel.setFrame(frame, display: true, animate: true)
        captureFrame()
        persistSettings()
    }

    private func clampToScreen(_ frame: inout NSRect, on panel: NSWindow) {
        guard let vf = (panel.screen ?? NSScreen.main)?.visibleFrame else { return }
        frame.origin.x = min(max(frame.origin.x, vf.minX), vf.maxX - frame.width)
        frame.origin.y = min(max(frame.origin.y, vf.minY), vf.maxY - frame.height)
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
        faceWidth = side
        let size = windowSize(faceWidth: side, caption: captionShown)
        let old = panel.frame
        // Keep the window's center fixed so it grows/shrinks in place regardless
        // of which screen corner it's parked in.
        let center = CGPoint(x: old.midX, y: old.midY)
        var frame = NSRect(x: center.x - size.width / 2,
                           y: center.y - size.height / 2,
                           width: size.width, height: size.height)
        clampToScreen(&frame, on: panel)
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
