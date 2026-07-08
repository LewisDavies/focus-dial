import SwiftUI
import Combine
import FocusDialCore

@MainActor
final class TimerViewModel: ObservableObject {
    @Published private(set) var fraction: Double = 0
    @Published private(set) var remaining: TimeInterval = 0
    @Published private(set) var isAlerting: Bool = false
    /// Incremented once per beep; drives the bell's bounce animation.
    @Published private(set) var pulseCount: Int = 0
    /// Incremented each time the face should flash (per beep, or once when
    /// sound is off); the view animates a fade-out on change.
    @Published private(set) var flashTick: Int = 0
    /// The current timer's label. Bound to the caption field for live editing,
    /// persisted on commit.
    @Published var label: String
    /// Bumped by the controller (e.g. the window lost focus) to ask the view to
    /// end label editing.
    @Published private(set) var endEditingTick: Int = 0

    /// Called whenever settings mutate so the controller can persist + apply them.
    var onSettingsChanged: ((TimerSettings) -> Void)?

    // Window-move hooks (centre-hub drag), wired by the controller.
    var onBeginMove: (() -> Void)?
    var onMove: (() -> Void)?
    var onEndMove: (() -> Void)?

    // Settings-toggle hooks, wired by the controller (used by the context menu).
    var onToggleAlwaysOnTop: (() -> Void)?
    var onToggleFloatOverFullscreen: (() -> Void)?
    var onToggleBeep: (() -> Void)?
    var onResize: ((CGFloat) -> Void)?
    /// Called when the caption should show/hide, so the controller resizes the window.
    var onWantsCaption: ((Bool) -> Void)?
    /// Called when label editing begins, so the controller makes the window key
    /// (a non-activating panel otherwise may not take keyboard input).
    var onBeginEdit: (() -> Void)?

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
        self.label = settings.label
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
            if settings.beepEnabled {
                isAlerting = true
                alert.play(count: settings.beepCount) // each beep -> pulseBell()
            } else {
                flashTick += 1 // still flash once when sound is off
            }
        }
        refresh(now: now)
    }

    private func refresh(now: Date) {
        fraction = state.fraction(at: now)
        remaining = state.remaining(at: now)
    }

    /// Called (once per beep) by the controller wiring the player's onBeep.
    /// Bounces the bell and flashes the face in sync with the sound.
    func pulseBell() {
        pulseCount += 1
        flashTick += 1
    }

    // MARK: Drag-to-set

    func beginDrag() { isDragging = true }

    /// `fraction` comes from `ClockGeometry.fraction(from:to:)` (CCW from top).
    func updateDrag(fraction: Double) {
        // Setting a new timer silences an in-progress alarm — no need to click
        // the bell first.
        if isAlerting {
            alert.stop()
            isAlerting = false
        }
        let d = ClockGeometry.duration(forFraction: fraction, faceSpan: faceSpan)
        state.set(duration: d, now: Date())
        refresh(now: Date())
    }

    func commitDrag() {
        isDragging = false
        let now = Date()
        settings.lastDuration = state.remaining(at: now)
        onSettingsChanged?(settings)
        persistRunning()
    }

    // MARK: Window move (centre-hub drag)

    func beginMove() { onBeginMove?() }
    func move() { onMove?() }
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
    func updateSettings(_ new: TimerSettings) {
        settings = new
        if label != new.label { label = new.label }
    }

    /// Trim and persist the label. Called by the view when editing ends.
    func commitLabel() {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed != label { label = trimmed }
        guard settings.label != trimmed else { return }
        settings.label = trimmed
        onSettingsChanged?(settings)
    }

    /// Ask the view to end label editing (e.g. after the window resigns key).
    func endEditing() { endEditingTick += 1 }

    private func persistRunning() {
        switch state.phase {
        case .running(let end): store.saveRunningEndDate(end)
        default: store.saveRunningEndDate(nil)
        }
    }
}
