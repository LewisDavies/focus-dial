import SwiftUI
import Combine
import TimeTimerCore

@MainActor
final class TimerViewModel: ObservableObject {
    @Published private(set) var fraction: Double = 0
    @Published private(set) var remaining: TimeInterval = 0
    @Published private(set) var isAlerting: Bool = false
    @Published var alertPulse: Bool = false
    @Published var flash: Bool = false

    /// Called whenever settings mutate so the controller can persist + apply them.
    var onSettingsChanged: ((TimerSettings) -> Void)?

    // Window-move hooks (⌘-drag), wired by the controller.
    var onBeginMove: (() -> Void)?
    var onMove: ((CGSize) -> Void)?
    var onEndMove: (() -> Void)?

    // Settings-toggle hooks, wired by the controller (used by the context menu).
    var onToggleAlwaysOnTop: (() -> Void)?
    var onToggleFloatOverFullscreen: (() -> Void)?
    var onToggleBeep: (() -> Void)?
    var onResize: ((CGFloat) -> Void)?

    private var state: TimerState
    private var settings: TimerSettings
    private let store: SettingsStore
    private let alert: AlertPlaying
    private let faceSpan: TimeInterval
    private var ticker: Timer?
    private var isDragging = false

    init(store: SettingsStore, settings: TimerSettings, alert: AlertPlaying, faceSpan: TimeInterval = 3600) {
        self.store = store
        self.settings = settings
        self.alert = alert
        self.faceSpan = faceSpan
        self.state = TimerState(faceSpan: faceSpan,
                                phase: store.restorePhase(faceSpan: faceSpan, now: Date()))
        refresh(now: Date())
        startTicker()
    }

    var beepEnabled: Bool { settings.beepEnabled }
    var currentSettingsSnapshot: TimerSettings { settings }

    private func startTicker() {
        ticker = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        guard !isDragging else { return }
        let now = Date()
        if state.tick(now: now) { // edge into done
            store.saveRunningEndDate(nil)
            triggerFlash()
            if settings.beepEnabled {
                isAlerting = true
                alert.play(count: settings.beepCount)
            }
        }
        refresh(now: now)
    }

    private func refresh(now: Date) {
        fraction = state.fraction(at: now)
        remaining = state.remaining(at: now)
    }

    private func triggerFlash() {
        flash = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.flash = false
        }
    }

    /// Called by the controller wiring the BeepPlayer's onBeep to pulse the bell.
    func pulseBell() {
        alertPulse.toggle()
    }

    // MARK: Drag-to-set

    func beginDrag() { isDragging = true }

    /// `fraction` comes from `ClockGeometry.fraction(from:to:)` (CCW from top).
    func updateDrag(fraction: Double) {
        let d = ClockGeometry.duration(forFraction: fraction, faceSpan: faceSpan)
        state.set(duration: d, now: Date())
        isAlerting = false
        refresh(now: Date())
    }

    func commitDrag() {
        isDragging = false
        let now = Date()
        settings.lastDuration = state.remaining(at: now)
        onSettingsChanged?(settings)
        persistRunning()
    }

    // MARK: Window move (⌘-drag)

    func beginMove() { onBeginMove?() }
    func move(translation: CGSize) { onMove?(translation) }
    func endMove() { onEndMove?() }

    // MARK: Controls

    func togglePause() {
        let now = Date()
        if state.isRunning {
            state.pause(now: now)
        } else {
            state.resume(now: now)
        }
        persistRunning()
        refresh(now: now)
    }

    func reset() {
        state.reset()
        isAlerting = false
        alert.stop()
        store.saveRunningEndDate(nil)
        refresh(now: Date())
    }

    func silenceAlert() {
        isAlerting = false
        alert.stop()
        state.reset()
        store.saveRunningEndDate(nil)
        refresh(now: Date())
    }

    func nudge(minutes: Int) {
        let now = Date()
        let base = state.remaining(at: now)
        state.set(duration: base + Double(minutes * 60), now: now)
        settings.lastDuration = state.remaining(at: now)
        onSettingsChanged?(settings)
        persistRunning()
        refresh(now: now)
    }

    /// Keep the settings the view model holds in sync when the controller mutates them.
    func updateSettings(_ new: TimerSettings) { settings = new }

    private func persistRunning() {
        switch state.phase {
        case .running(let end): store.saveRunningEndDate(end)
        default: store.saveRunningEndDate(nil)
        }
    }
}
