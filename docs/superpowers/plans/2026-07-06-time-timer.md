# Time Timer Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a personal macOS menu-bar utility that reproduces the physical Time Timer — a frameless, always-on-top circular clock face whose red wedge shrinks as time elapses, set by dragging around the dial.

**Architecture:** A Swift Package with a pure, unit-tested core library (`TimeTimerCore`: geometry, timer state machine, settings persistence) and an AppKit-hosted executable (`TimeTimer`) that presents a borderless floating `NSPanel` hosting a SwiftUI clock face, driven by an `ObservableObject` view model that bridges the core state. The timer is modelled as a single value type today but the code is structured so multiple timers are additive later (no global singletons in the core).

**Tech Stack:** Swift 5.9+, SwiftUI + AppKit (`NSPanel`, `NSStatusItem`, `NSHostingView`), AVAudioEngine (synthesised beep), `SMAppService` (login item), Carbon `RegisterEventHotKey` (global hotkey), XCTest. Built with SwiftPM; packaged into a `.app` bundle by a shell script.

## Global Constraints

- Deployment target: **macOS 14.0** (Sonoma) or later. Set in `Package.swift` via `.macOS(.v14)`.
- No third-party dependencies. Only Apple frameworks.
- No Dock icon: activation policy `.accessory` (code) + `LSUIElement=true` (bundle Info.plist).
- Always-on-top defaults **ON**; "float over fullscreen" defaults **ON**; beep defaults **ON** with count **5**; launch-at-login defaults **OFF**.
- The face is a **60-minute calibrated face**: full circle = 3600 seconds. `faceSpan = 3600` is the single source of truth (a stored constant, not hard-coded at call sites), so alternate faces are a later change.
- Duration snaps to whole **minutes** (60-second increments).
- Timer **hard-stops at zero** — never counts negative.
- The angular convention is **counterclockwise from 12 o'clock**, in a top-left-origin (y-down) coordinate space, matching SwiftUI local coordinates and the physical timer's numeral layout (0 at top, 15 at 9 o'clock, 30 at bottom). Every geometry function and the wedge/numeral rendering must obey this.
- All persisted state lives in `UserDefaults` via `SettingsStore`; a running timer is persisted as its **absolute end `Date`**, and restoring a past deadline yields `.done` with **no retroactive alarm**.

---

### Task 1: Project scaffold

**Files:**
- Create: `Package.swift`
- Create: `Sources/TimeTimerCore/Version.swift`
- Create: `Sources/TimeTimer/main.swift`
- Create: `Tests/TimeTimerCoreTests/ScaffoldTests.swift`
- Create: `.gitignore`

**Interfaces:**
- Consumes: nothing.
- Produces: package with library target `TimeTimerCore`, executable target `TimeTimer` (depends on core), test target `TimeTimerCoreTests`. Public symbol `TimeTimerCore.coreVersion: String`.

- [ ] **Step 1: Write `.gitignore`**

```gitignore
.DS_Store
.build/
*.xcodeproj
build/
TimeTimer.app/
```

- [ ] **Step 2: Write `Package.swift`**

```swift
// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TimeTimer",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "TimeTimerCore"),
        .executableTarget(
            name: "TimeTimer",
            dependencies: ["TimeTimerCore"]
        ),
        .testTarget(
            name: "TimeTimerCoreTests",
            dependencies: ["TimeTimerCore"]
        ),
    ]
)
```

- [ ] **Step 3: Write the failing test**

`Tests/TimeTimerCoreTests/ScaffoldTests.swift`:

```swift
import XCTest
@testable import TimeTimerCore

final class ScaffoldTests: XCTestCase {
    func testCoreVersionIsNonEmpty() {
        XCTAssertFalse(coreVersion.isEmpty)
    }
}
```

- [ ] **Step 4: Run test to verify it fails**

Run: `swift test 2>&1 | tail -20`
Expected: FAIL — `cannot find 'coreVersion' in scope`.

- [ ] **Step 5: Write minimal core source**

`Sources/TimeTimerCore/Version.swift`:

```swift
public let coreVersion = "0.1.0"
```

- [ ] **Step 6: Write the executable stub**

`Sources/TimeTimer/main.swift`:

```swift
import TimeTimerCore

// Replaced with the real AppKit bootstrap in Task 5.
print("TimeTimer core \(coreVersion)")
```

- [ ] **Step 7: Run tests and build to verify**

Run: `swift test 2>&1 | tail -20`
Expected: PASS.
Run: `swift build 2>&1 | tail -5`
Expected: `Build complete!`

- [ ] **Step 8: Commit**

```bash
cd /Users/lewis/time-timer
git init
git add -A
git commit -m "chore: scaffold Swift package with core, app, and test targets"
```

---

### Task 2: Clock geometry

**Files:**
- Create: `Sources/TimeTimerCore/ClockGeometry.swift`
- Test: `Tests/TimeTimerCoreTests/ClockGeometryTests.swift`

**Interfaces:**
- Consumes: nothing.
- Produces:
  - `ClockGeometry.fraction(from center: CGPoint, to point: CGPoint) -> Double` — position on the dial as a fraction `[0,1)` of a full turn, measured **counterclockwise from 12 o'clock**, y-down coords; returns `0` when `point == center`.
  - `ClockGeometry.duration(forFraction fraction: Double, faceSpan: TimeInterval, snapSeconds: TimeInterval = 60) -> TimeInterval` — snapped, clamped to `[0, faceSpan]`.
  - `ClockGeometry.fraction(forRemaining remaining: TimeInterval, faceSpan: TimeInterval) -> Double` — filled fraction `[0,1]`.

- [ ] **Step 1: Write the failing test**

`Tests/TimeTimerCoreTests/ClockGeometryTests.swift`:

```swift
import XCTest
import CoreGraphics
@testable import TimeTimerCore

final class ClockGeometryTests: XCTestCase {
    let center = CGPoint(x: 100, y: 100)

    func testFractionUpIsZero() {
        let up = CGPoint(x: 100, y: 0) // straight up (y-down)
        XCTAssertEqual(ClockGeometry.fraction(from: center, to: up), 0, accuracy: 1e-9)
    }

    func testFractionLeftIsQuarterCounterclockwise() {
        let left = CGPoint(x: 0, y: 100) // 9 o'clock, a quarter turn CCW from top
        XCTAssertEqual(ClockGeometry.fraction(from: center, to: left), 0.25, accuracy: 1e-9)
    }

    func testFractionDownIsHalf() {
        let down = CGPoint(x: 100, y: 200)
        XCTAssertEqual(ClockGeometry.fraction(from: center, to: down), 0.5, accuracy: 1e-9)
    }

    func testFractionRightIsThreeQuarters() {
        let right = CGPoint(x: 200, y: 100) // 3 o'clock
        XCTAssertEqual(ClockGeometry.fraction(from: center, to: right), 0.75, accuracy: 1e-9)
    }

    func testFractionAtCenterIsZero() {
        XCTAssertEqual(ClockGeometry.fraction(from: center, to: center), 0)
    }

    func testDurationHalfFaceIsThirtyMinutes() {
        XCTAssertEqual(ClockGeometry.duration(forFraction: 0.5, faceSpan: 3600), 1800, accuracy: 1e-9)
    }

    func testDurationSnapsToNearestMinute() {
        // 0.4139 * 3600 = 1490.04s -> rounds to 1500s (25 min)
        XCTAssertEqual(ClockGeometry.duration(forFraction: 0.4139, faceSpan: 3600), 1500, accuracy: 1e-9)
    }

    func testDurationClampsAboveOne() {
        XCTAssertEqual(ClockGeometry.duration(forFraction: 1.2, faceSpan: 3600), 3600, accuracy: 1e-9)
    }

    func testTinyFractionSnapsToZero() {
        XCTAssertEqual(ClockGeometry.duration(forFraction: 0.0001, faceSpan: 3600), 0, accuracy: 1e-9)
    }

    func testFractionForRemaining() {
        XCTAssertEqual(ClockGeometry.fraction(forRemaining: 1800, faceSpan: 3600), 0.5, accuracy: 1e-9)
        XCTAssertEqual(ClockGeometry.fraction(forRemaining: -10, faceSpan: 3600), 0, accuracy: 1e-9)
        XCTAssertEqual(ClockGeometry.fraction(forRemaining: 9999, faceSpan: 3600), 1, accuracy: 1e-9)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter ClockGeometryTests 2>&1 | tail -20`
Expected: FAIL — `cannot find 'ClockGeometry' in scope`.

- [ ] **Step 3: Write minimal implementation**

`Sources/TimeTimerCore/ClockGeometry.swift`:

```swift
import Foundation
import CoreGraphics

/// Pure geometry for the dial. Angles are measured **counterclockwise from
/// 12 o'clock** in a top-left-origin (y grows downward) coordinate space,
/// matching SwiftUI local coordinates and the physical Time Timer's numerals
/// (0 at top, 15 at 9 o'clock, 30 at bottom).
public enum ClockGeometry {

    /// Fraction in `[0, 1)` of a full turn, CCW from 12 o'clock.
    /// Returns `0` when `point` coincides with `center`.
    public static func fraction(from center: CGPoint, to point: CGPoint) -> Double {
        let dx = Double(point.x - center.x)
        let dy = Double(point.y - center.y)
        if dx == 0 && dy == 0 { return 0 }
        // "Up" on screen is -y. Counterclockwise on screen moves toward -x.
        var angle = atan2(-dx, -dy) // 0 at up, +pi/2 at left, pi at down
        if angle < 0 { angle += 2 * .pi }
        return angle / (2 * .pi)
    }

    /// Duration for a dial fraction, snapped to `snapSeconds`, clamped to `[0, faceSpan]`.
    public static func duration(forFraction fraction: Double,
                                faceSpan: TimeInterval,
                                snapSeconds: TimeInterval = 60) -> TimeInterval {
        let raw = fraction * faceSpan
        let snapped = snapSeconds > 0 ? (raw / snapSeconds).rounded() * snapSeconds : raw
        return min(max(snapped, 0), faceSpan)
    }

    /// Fraction of the face `[0, 1]` that should be filled for `remaining` seconds.
    public static func fraction(forRemaining remaining: TimeInterval,
                                faceSpan: TimeInterval) -> Double {
        guard faceSpan > 0 else { return 0 }
        return min(max(remaining / faceSpan, 0), 1)
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter ClockGeometryTests 2>&1 | tail -20`
Expected: PASS (all 11 assertions across the test methods).

- [ ] **Step 5: Commit**

```bash
git add Sources/TimeTimerCore/ClockGeometry.swift Tests/TimeTimerCoreTests/ClockGeometryTests.swift
git commit -m "feat: add clock geometry (CCW-from-top dial math)"
```

---

### Task 3: Timer state machine

**Files:**
- Create: `Sources/TimeTimerCore/TimerState.swift`
- Test: `Tests/TimeTimerCoreTests/TimerStateTests.swift`

**Interfaces:**
- Consumes: `ClockGeometry.fraction(forRemaining:faceSpan:)` from Task 2.
- Produces:
  - `enum TimerPhase: Equatable { case idle; case running(endDate: Date); case paused(remaining: TimeInterval); case done }`
  - `struct TimerState: Equatable` with `let faceSpan: TimeInterval`, `private(set) var phase: TimerPhase`, `init(faceSpan: TimeInterval = 3600, phase: TimerPhase = .idle)`.
  - Methods: `remaining(at:) -> TimeInterval`, `fraction(at:) -> Double`, `var isRunning: Bool`, `var isDone: Bool`, `mutating set(duration:now:)`, `mutating pause(now:)`, `mutating resume(now:)`, `mutating reset()`, `@discardableResult mutating tick(now:) -> Bool` (returns `true` only on the edge into `.done`).

- [ ] **Step 1: Write the failing test**

`Tests/TimeTimerCoreTests/TimerStateTests.swift`:

```swift
import XCTest
@testable import TimeTimerCore

final class TimerStateTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_000_000)

    func testStartsIdle() {
        let s = TimerState()
        XCTAssertEqual(s.phase, .idle)
        XCTAssertEqual(s.remaining(at: t0), 0)
        XCTAssertFalse(s.isRunning)
    }

    func testSetDurationBeginsRunning() {
        var s = TimerState()
        s.set(duration: 1500, now: t0)
        XCTAssertTrue(s.isRunning)
        XCTAssertEqual(s.remaining(at: t0), 1500, accuracy: 1e-6)
        XCTAssertEqual(s.remaining(at: t0.addingTimeInterval(500)), 1000, accuracy: 1e-6)
    }

    func testSetDurationZeroResetsToIdle() {
        var s = TimerState()
        s.set(duration: 0, now: t0)
        XCTAssertEqual(s.phase, .idle)
    }

    func testSetDurationClampsToFaceSpan() {
        var s = TimerState(faceSpan: 3600)
        s.set(duration: 9999, now: t0)
        XCTAssertEqual(s.remaining(at: t0), 3600, accuracy: 1e-6)
    }

    func testRemainingNeverGoesNegative() {
        var s = TimerState()
        s.set(duration: 60, now: t0)
        XCTAssertEqual(s.remaining(at: t0.addingTimeInterval(120)), 0)
    }

    func testPauseFreezesRemaining() {
        var s = TimerState()
        s.set(duration: 1000, now: t0)
        s.pause(now: t0.addingTimeInterval(300))
        XCTAssertEqual(s.remaining(at: t0.addingTimeInterval(999)), 700, accuracy: 1e-6)
    }

    func testResumeContinuesFromPaused() {
        var s = TimerState()
        s.set(duration: 1000, now: t0)
        s.pause(now: t0.addingTimeInterval(300)) // 700 left
        s.resume(now: t0.addingTimeInterval(1000))
        XCTAssertEqual(s.remaining(at: t0.addingTimeInterval(1100)), 600, accuracy: 1e-6)
    }

    func testResetGoesIdle() {
        var s = TimerState()
        s.set(duration: 1000, now: t0)
        s.reset()
        XCTAssertEqual(s.phase, .idle)
    }

    func testTickTransitionsToDoneExactlyOnce() {
        var s = TimerState()
        s.set(duration: 60, now: t0)
        XCTAssertFalse(s.tick(now: t0.addingTimeInterval(30))) // still running
        XCTAssertTrue(s.tick(now: t0.addingTimeInterval(60)))  // edge into done
        XCTAssertTrue(s.isDone)
        XCTAssertFalse(s.tick(now: t0.addingTimeInterval(90))) // already done
        XCTAssertEqual(s.remaining(at: t0.addingTimeInterval(90)), 0)
    }

    func testFractionMatchesGeometry() {
        var s = TimerState(faceSpan: 3600)
        s.set(duration: 1800, now: t0)
        XCTAssertEqual(s.fraction(at: t0), 0.5, accuracy: 1e-9)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter TimerStateTests 2>&1 | tail -20`
Expected: FAIL — `cannot find 'TimerState' in scope`.

- [ ] **Step 3: Write minimal implementation**

`Sources/TimeTimerCore/TimerState.swift`:

```swift
import Foundation

public enum TimerPhase: Equatable {
    case idle
    case running(endDate: Date)
    case paused(remaining: TimeInterval)
    case done
}

/// The complete state of one timer. A value type — multiple timers are just
/// multiple `TimerState`s; there is no global timer singleton.
public struct TimerState: Equatable {
    public let faceSpan: TimeInterval
    public private(set) var phase: TimerPhase

    public init(faceSpan: TimeInterval = 3600, phase: TimerPhase = .idle) {
        self.faceSpan = faceSpan
        self.phase = phase
    }

    public func remaining(at now: Date) -> TimeInterval {
        switch phase {
        case .idle, .done: return 0
        case .running(let end): return max(end.timeIntervalSince(now), 0)
        case .paused(let r): return max(r, 0)
        }
    }

    public func fraction(at now: Date) -> Double {
        ClockGeometry.fraction(forRemaining: remaining(at: now), faceSpan: faceSpan)
    }

    public var isRunning: Bool { if case .running = phase { return true }; return false }
    public var isDone: Bool { phase == .done }

    /// Set a duration and begin running immediately. Duration `<= 0` resets to idle.
    public mutating func set(duration: TimeInterval, now: Date) {
        let d = min(max(duration, 0), faceSpan)
        phase = d <= 0 ? .idle : .running(endDate: now.addingTimeInterval(d))
    }

    public mutating func pause(now: Date) {
        guard case .running(let end) = phase else { return }
        phase = .paused(remaining: max(end.timeIntervalSince(now), 0))
    }

    public mutating func resume(now: Date) {
        guard case .paused(let r) = phase, r > 0 else { return }
        phase = .running(endDate: now.addingTimeInterval(r))
    }

    public mutating func reset() {
        phase = .idle
    }

    /// Advance logic. Returns `true` only on the transition into `.done`,
    /// so the caller fires the alert exactly once.
    @discardableResult
    public mutating func tick(now: Date) -> Bool {
        if case .running(let end) = phase, now >= end {
            phase = .done
            return true
        }
        return false
    }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `swift test --filter TimerStateTests 2>&1 | tail -20`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add Sources/TimeTimerCore/TimerState.swift Tests/TimeTimerCoreTests/TimerStateTests.swift
git commit -m "feat: add timer state machine with end-date model"
```

---

### Task 4: Settings model and persistence store

**Files:**
- Create: `Sources/TimeTimerCore/TimerSettings.swift`
- Create: `Sources/TimeTimerCore/SettingsStore.swift`
- Test: `Tests/TimeTimerCoreTests/SettingsStoreTests.swift`

**Interfaces:**
- Consumes: `TimerPhase` from Task 3.
- Produces:
  - `struct FrameRect: Codable, Equatable { var x, y, width, height: Double }`.
  - `struct TimerSettings: Codable, Equatable` with fields `alwaysOnTop`, `floatOverFullscreen`, `beepEnabled`, `beepCount`, `launchAtLogin`, `lastDuration`, `windowFrame: FrameRect?`, all defaulted per Global Constraints via a memberwise `init`.
  - `final class SettingsStore` with `init(defaults: UserDefaults = .standard)`, `load() -> TimerSettings`, `save(_:)`, `saveRunningEndDate(_ date: Date?)`, `restorePhase(faceSpan: TimeInterval, now: Date) -> TimerPhase`.

- [ ] **Step 1: Write the failing test**

`Tests/TimeTimerCoreTests/SettingsStoreTests.swift`:

```swift
import XCTest
@testable import TimeTimerCore

final class SettingsStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "test.timetimer.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testDefaultsMatchSpec() {
        let s = TimerSettings()
        XCTAssertTrue(s.alwaysOnTop)
        XCTAssertTrue(s.floatOverFullscreen)
        XCTAssertTrue(s.beepEnabled)
        XCTAssertEqual(s.beepCount, 5)
        XCTAssertFalse(s.launchAtLogin)
        XCTAssertEqual(s.lastDuration, 25 * 60)
        XCTAssertNil(s.windowFrame)
    }

    func testLoadWithoutSavedDataReturnsDefaults() {
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.load(), TimerSettings())
    }

    func testSaveThenLoadRoundTrips() {
        let store = SettingsStore(defaults: defaults)
        var s = TimerSettings()
        s.beepEnabled = false
        s.beepCount = 7
        s.windowFrame = FrameRect(x: 10, y: 20, width: 300, height: 300)
        store.save(s)
        XCTAssertEqual(store.load(), s)
    }

    func testRestorePhaseNilWhenNoEndDate() {
        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.restorePhase(faceSpan: 3600, now: Date()), .idle)
    }

    func testRestorePhaseRunningWhenEndInFuture() {
        let store = SettingsStore(defaults: defaults)
        let now = Date()
        let end = now.addingTimeInterval(120)
        store.saveRunningEndDate(end)
        XCTAssertEqual(store.restorePhase(faceSpan: 3600, now: now), .running(endDate: end))
    }

    func testRestorePhaseDoneWhenEndInPastNoRetroAlarm() {
        let store = SettingsStore(defaults: defaults)
        let now = Date()
        store.saveRunningEndDate(now.addingTimeInterval(-60))
        XCTAssertEqual(store.restorePhase(faceSpan: 3600, now: now), .done)
    }

    func testSaveNilEndDateClears() {
        let store = SettingsStore(defaults: defaults)
        store.saveRunningEndDate(Date().addingTimeInterval(60))
        store.saveRunningEndDate(nil)
        XCTAssertEqual(store.restorePhase(faceSpan: 3600, now: Date()), .idle)
    }
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `swift test --filter SettingsStoreTests 2>&1 | tail -20`
Expected: FAIL — `cannot find 'TimerSettings'` / `'SettingsStore'`.

- [ ] **Step 3: Write the settings model**

`Sources/TimeTimerCore/TimerSettings.swift`:

```swift
import Foundation

/// Codable rectangle so the core stays free of AppKit/CoreGraphics window types.
public struct FrameRect: Codable, Equatable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }
}

public struct TimerSettings: Codable, Equatable {
    public var alwaysOnTop: Bool
    public var floatOverFullscreen: Bool
    public var beepEnabled: Bool
    public var beepCount: Int
    public var launchAtLogin: Bool
    public var lastDuration: TimeInterval
    public var windowFrame: FrameRect?

    public init(alwaysOnTop: Bool = true,
                floatOverFullscreen: Bool = true,
                beepEnabled: Bool = true,
                beepCount: Int = 5,
                launchAtLogin: Bool = false,
                lastDuration: TimeInterval = 25 * 60,
                windowFrame: FrameRect? = nil) {
        self.alwaysOnTop = alwaysOnTop
        self.floatOverFullscreen = floatOverFullscreen
        self.beepEnabled = beepEnabled
        self.beepCount = beepCount
        self.launchAtLogin = launchAtLogin
        self.lastDuration = lastDuration
        self.windowFrame = windowFrame
    }
}
```

- [ ] **Step 4: Write the store**

`Sources/TimeTimerCore/SettingsStore.swift`:

```swift
import Foundation

public final class SettingsStore {
    private let defaults: UserDefaults
    private let settingsKey = "timeTimer.settings"
    private let endDateKey = "timeTimer.runningEndDate"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> TimerSettings {
        guard let data = defaults.data(forKey: settingsKey),
              let decoded = try? JSONDecoder().decode(TimerSettings.self, from: data)
        else { return TimerSettings() }
        return decoded
    }

    public func save(_ settings: TimerSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: settingsKey)
    }

    public func saveRunningEndDate(_ date: Date?) {
        if let date {
            defaults.set(date, forKey: endDateKey)
        } else {
            defaults.removeObject(forKey: endDateKey)
        }
    }

    /// No retroactive alarm: a persisted deadline already in the past restores
    /// as `.done`; an absent deadline restores as `.idle`.
    public func restorePhase(faceSpan: TimeInterval, now: Date) -> TimerPhase {
        guard let end = defaults.object(forKey: endDateKey) as? Date else { return .idle }
        return end > now ? .running(endDate: end) : .done
    }
}
```

- [ ] **Step 5: Run tests to verify they pass**

Run: `swift test --filter SettingsStoreTests 2>&1 | tail -20`
Expected: PASS.

- [ ] **Step 6: Run the whole core suite**

Run: `swift test 2>&1 | tail -10`
Expected: PASS — all tests green.

- [ ] **Step 7: Commit**

```bash
git add Sources/TimeTimerCore/TimerSettings.swift Sources/TimeTimerCore/SettingsStore.swift Tests/TimeTimerCoreTests/SettingsStoreTests.swift
git commit -m "feat: add settings model and UserDefaults-backed store"
```

---

### Task 5: App bootstrap, activation policy, and menu-bar status item

**Files:**
- Modify: `Sources/TimeTimer/main.swift` (replace stub)
- Create: `Sources/TimeTimer/AppDelegate.swift`
- Create: `Sources/TimeTimer/AppController.swift`

**Interfaces:**
- Consumes: `SettingsStore`, `TimerSettings` from Task 4.
- Produces:
  - `final class AppDelegate: NSObject, NSApplicationDelegate` holding an `AppController`.
  - `final class AppController` (`@MainActor`) that owns the `SettingsStore`, `TimerSettings`, and an `NSStatusItem`; exposes `func start()`. Later tasks add the window (Task 6), view model wiring (Task 8), menus (Task 10), etc. Its public surface for later tasks: `var settings: TimerSettings` and `func persistSettings()`.

- [ ] **Step 1: Replace `main.swift` with the AppKit bootstrap**

`Sources/TimeTimer/main.swift`:

```swift
import AppKit

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// No Dock icon; behaves like an LSUIElement agent even from `swift run`.
app.setActivationPolicy(.accessory)
app.run()
```

- [ ] **Step 2: Write the app delegate**

`Sources/TimeTimer/AppDelegate.swift`:

```swift
import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller = AppController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        controller.start()
    }
}
```

- [ ] **Step 3: Write the controller with a status item**

`Sources/TimeTimer/AppController.swift`:

```swift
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
```

- [ ] **Step 4: Build**

Run: `swift build 2>&1 | tail -5`
Expected: `Build complete!`

- [ ] **Step 5: Run and verify manually**

Run: `swift run TimeTimer` (leave it running).
Expected, observe:
- A `timer` icon appears in the macOS menu bar.
- **No** icon appears in the Dock.
- Clicking the menu-bar icon shows a menu with "Quit Time Timer"; choosing it exits.
Stop with the menu's Quit item (or Ctrl-C in the terminal).

- [ ] **Step 6: Commit**

```bash
git add Sources/TimeTimer/main.swift Sources/TimeTimer/AppDelegate.swift Sources/TimeTimer/AppController.swift
git commit -m "feat: menu-bar app bootstrap with accessory activation policy"
```

---

### Task 6: Floating borderless panel (always-on-top + spaces behavior)

**Files:**
- Create: `Sources/TimeTimer/FloatingPanel.swift`
- Modify: `Sources/TimeTimer/AppController.swift`

**Interfaces:**
- Consumes: `TimerSettings` (`alwaysOnTop`, `floatOverFullscreen`, `windowFrame`).
- Produces:
  - `final class FloatingPanel: NSPanel` — borderless, transparent, movable-by-background, `canBecomeKey == true`.
  - `AppController.applyWindowSettings()` that sets `level` and `collectionBehavior` from `settings`, and `AppController` now creates and shows the panel in `start()` with a temporary placeholder content view.

- [ ] **Step 1: Write the panel subclass**

`Sources/TimeTimer/FloatingPanel.swift`:

```swift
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
        isMovableByWindowBackground = true
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}
```

- [ ] **Step 2: Wire the panel into the controller**

In `Sources/TimeTimer/AppController.swift`, add a stored property and creation logic. Add near the other properties:

```swift
    private(set) var panel: FloatingPanel?
    private let defaultSize = CGSize(width: 300, height: 300)
```

Replace `start()` with:

```swift
    func start() {
        setUpStatusItem()
        setUpPanel()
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
```

- [ ] **Step 3: Build**

Run: `swift build 2>&1 | tail -5`
Expected: `Build complete!`

- [ ] **Step 4: Run and verify manually**

Run: `swift run TimeTimer`
Expected, observe:
- A translucent red circle floats near the top-right of the screen with a drop shadow and no title bar.
- Dragging anywhere on the circle moves the window.
- Open another app and click into it — the circle **stays visible on top**.
- Put a document/browser into fullscreen — the circle **remains visible over the fullscreen space** (because `floatOverFullscreen` defaults on).
Quit via the menu-bar icon.

- [ ] **Step 5: Commit**

```bash
git add Sources/TimeTimer/FloatingPanel.swift Sources/TimeTimer/AppController.swift
git commit -m "feat: floating borderless panel with always-on-top and spaces behavior"
```

---

### Task 7: Clock face rendering (SwiftUI)

**Files:**
- Create: `Sources/TimeTimer/ClockFaceView.swift`

**Interfaces:**
- Consumes: nothing yet (renders from plain parameters; the view model arrives in Task 8).
- Produces:
  - `struct ClockFaceView: View` taking `fraction: Double`, `isAlerting: Bool`, `alertPulse: Bool`. Renders: white disk, minute ticks, 5-minute numerals (0 at top increasing CCW), red wedge for `fraction` (CCW from top), a center hub, and a bell symbol overlay when `isAlerting`.
  - `func wedgePath(in rect: CGRect, fraction: Double) -> Path` — sector built by sampling, CCW from top, unambiguous regardless of `addArc` semantics.

- [ ] **Step 1: Write the view**

`Sources/TimeTimer/ClockFaceView.swift`:

```swift
import SwiftUI

struct ClockFaceView: View {
    var fraction: Double          // 0...1 of the face filled (red)
    var isAlerting: Bool = false
    var alertPulse: Bool = false  // toggled by the beep couplets to pulse the bell

    private let wedgeColor = Color(red: 0.90, green: 0.16, blue: 0.16)

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let rect = CGRect(x: (geo.size.width - side) / 2,
                              y: (geo.size.height - side) / 2,
                              width: side, height: side)
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let radius = side / 2

            ZStack {
                Circle()
                    .fill(Color.white)
                    .frame(width: side, height: side)
                    .position(center)

                wedgePath(in: rect, fraction: fraction)
                    .fill(wedgeColor)

                ticks(center: center, radius: radius)
                numerals(center: center, radius: radius, side: side)

                Circle()
                    .fill(Color.black)
                    .frame(width: side * 0.06, height: side * 0.06)
                    .position(center)

                Circle()
                    .stroke(Color.black.opacity(0.15), lineWidth: max(1, side * 0.01))
                    .frame(width: side, height: side)
                    .position(center)

                if isAlerting {
                    Image(systemName: "bell.fill")
                        .font(.system(size: side * 0.22, weight: .bold))
                        .foregroundStyle(.black)
                        .scaleEffect(alertPulse ? 1.15 : 0.9)
                        .position(center)
                        .accessibilityLabel("Silence alarm")
                }
            }
        }
    }

    // Sector from 12 o'clock, sweeping counterclockwise by `fraction` of a turn.
    func wedgePath(in rect: CGRect, fraction: Double) -> Path {
        var path = Path()
        guard fraction > 0 else { return path }
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        path.move(to: center)
        let steps = max(2, Int(fraction * 360))
        for i in 0...steps {
            let phi = fraction * 2 * .pi * Double(i) / Double(steps) // CCW from top
            let x = center.x - CGFloat(sin(phi)) * radius
            let y = center.y - CGFloat(cos(phi)) * radius
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.closeSubpath()
        return path
    }

    private func ticks(center: CGPoint, radius: CGFloat) -> some View {
        ForEach(0..<60, id: \.self) { minute in
            let isMajor = minute % 5 == 0
            let phi = Double(minute) / 60.0 * 2 * .pi // CCW from top
            let outer = radius * 0.90
            let inner = radius * (isMajor ? 0.80 : 0.85)
            let dir = CGPoint(x: -sin(phi), y: -cos(phi))
            Path { p in
                p.move(to: CGPoint(x: center.x + CGFloat(dir.x) * inner,
                                   y: center.y + CGFloat(dir.y) * inner))
                p.addLine(to: CGPoint(x: center.x + CGFloat(dir.x) * outer,
                                      y: center.y + CGFloat(dir.y) * outer))
            }
            .stroke(Color.black, lineWidth: isMajor ? 2 : 1)
        }
    }

    private func numerals(center: CGPoint, radius: CGFloat, side: CGFloat) -> some View {
        ForEach(Array(stride(from: 0, to: 60, by: 5)), id: \.self) { minute in
            let phi = Double(minute) / 60.0 * 2 * .pi // CCW from top
            let r = radius * 0.68
            let x = center.x - CGFloat(sin(phi)) * r
            let y = center.y - CGFloat(cos(phi)) * r
            Text("\(minute)")
                .font(.system(size: side * 0.075, weight: .bold, design: .rounded))
                .foregroundStyle(.black)
                .position(x: x, y: y)
        }
    }
}
```

- [ ] **Step 2: Add a temporary preview harness in the controller to eyeball it**

In `Sources/TimeTimer/AppController.swift`, temporarily replace the placeholder content in `setUpPanel()` with the SwiftUI face at a fixed fraction. Add `import SwiftUI` at the top, and swap the placeholder block for:

```swift
        let host = NSHostingView(rootView: ClockFaceView(fraction: 0.42))
        host.frame = NSRect(origin: .zero, size: rect.size)
        panel.contentView = host
```

(This is throwaway wiring; Task 8 replaces it with the live view model.)

- [ ] **Step 3: Build**

Run: `swift build 2>&1 | tail -5`
Expected: `Build complete!`

- [ ] **Step 4: Run and verify manually**

Run: `swift run TimeTimer`
Expected, observe:
- A white circular clock face with a black bezel ring, 60 tick marks (every 5th heavier), bold numerals `0 5 10 … 55` with **0 at the top, 15 at 9 o'clock (left), 30 at the bottom, 45 at 3 o'clock (right)**.
- A red wedge covering ~42% of the face, sweeping **counterclockwise from the top** (its edge lands near the 25 mark).
- A small black hub at the center.
Quit via the menu bar.

- [ ] **Step 5: Commit**

```bash
git add Sources/TimeTimer/ClockFaceView.swift Sources/TimeTimer/AppController.swift
git commit -m "feat: render calibrated 60-minute clock face with CCW wedge"
```

---

### Task 8: View model, ticking, and interaction (drag/keys)

**Files:**
- Create: `Sources/TimeTimer/AlertPlaying.swift`
- Create: `Sources/TimeTimer/TimerViewModel.swift`
- Modify: `Sources/TimeTimer/ClockFaceView.swift`
- Modify: `Sources/TimeTimer/AppController.swift`

**Interfaces:**
- Consumes: `TimerState`, `TimerSettings`, `SettingsStore`, `ClockGeometry` (core); `ClockFaceView` (Task 7).
- Produces:
  - `protocol AlertPlaying: AnyObject { func play(count: Int); func stop() }` and a no-op `final class SilentAlertPlayer: AlertPlaying` (real audio arrives in Task 9).
  - `@MainActor final class TimerViewModel: ObservableObject` with published `fraction`, `remaining`, `isAlerting`, `alertPulse`, and settings-relevant fields; methods `beginDrag()`, `updateDrag(fraction:)`, `commitDrag()`, `togglePause()`, `reset()`, `silenceAlert()`, `nudge(minutes:)`. Holds `onSettingsChanged: ((TimerSettings) -> Void)?`.
  - `ClockFaceView` gains a `@ObservedObject var model: TimerViewModel` initializer, drag gesture, and key handling.
  - `AppController` constructs the view model (injecting `store` and a `SilentAlertPlayer`) and hosts `ClockFaceView(model:)`.

- [ ] **Step 1: Write the alert protocol + silent stub**

`Sources/TimeTimer/AlertPlaying.swift`:

```swift
import Foundation

protocol AlertPlaying: AnyObject {
    func play(count: Int)
    func stop()
}

/// Placeholder used until the real synthesiser lands in Task 9.
final class SilentAlertPlayer: AlertPlaying {
    func play(count: Int) {}
    func stop() {}
}
```

- [ ] **Step 2: Write the view model**

`Sources/TimeTimer/TimerViewModel.swift`:

```swift
import SwiftUI
import Combine
import TimeTimerCore

@MainActor
final class TimerViewModel: ObservableObject {
    @Published private(set) var fraction: Double = 0
    @Published private(set) var remaining: TimeInterval = 0
    @Published private(set) var isAlerting: Bool = false
    @Published var alertPulse: Bool = false

    /// Called whenever settings mutate so the controller can persist + apply them.
    var onSettingsChanged: ((TimerSettings) -> Void)?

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
                alert.play(count: settings.beepCount)
            }
        }
        refresh(now: now)
    }

    private func refresh(now: Date) {
        fraction = state.fraction(at: now)
        remaining = state.remaining(at: now)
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
```

- [ ] **Step 3: Rewrite `ClockFaceView` to be model-driven with gesture + keys**

Replace the top of `Sources/TimeTimer/ClockFaceView.swift` (the struct declaration and `body`) so it observes the model. Keep `wedgePath`, `ticks`, `numerals` exactly as written in Task 7. New declaration and `body`:

```swift
import SwiftUI
import TimeTimerCore

struct ClockFaceView: View {
    @ObservedObject var model: TimerViewModel
    @FocusState private var focused: Bool

    private let wedgeColor = Color(red: 0.90, green: 0.16, blue: 0.16)

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let rect = CGRect(x: (geo.size.width - side) / 2,
                              y: (geo.size.height - side) / 2,
                              width: side, height: side)
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let radius = side / 2

            ZStack {
                Circle().fill(Color.white).frame(width: side, height: side).position(center)
                wedgePath(in: rect, fraction: model.fraction).fill(wedgeColor)
                ticks(center: center, radius: radius)
                numerals(center: center, radius: radius, side: side)
                Circle().fill(Color.black).frame(width: side * 0.06, height: side * 0.06).position(center)
                Circle().stroke(Color.black.opacity(0.15), lineWidth: max(1, side * 0.01))
                    .frame(width: side, height: side).position(center)

                if model.isAlerting {
                    Image(systemName: "bell.fill")
                        .font(.system(size: side * 0.22, weight: .bold))
                        .foregroundStyle(.black)
                        .scaleEffect(model.alertPulse ? 1.15 : 0.9)
                        .position(center)
                        .onTapGesture { model.silenceAlert() }
                        .accessibilityLabel("Silence alarm")
                }
            }
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if model.isAlerting { return }
                        model.beginDrag()
                        let f = ClockGeometry.fraction(from: center, to: value.location)
                        model.updateDrag(fraction: f)
                    }
                    .onEnded { _ in model.commitDrag() }
            )
            .focusable()
            .focused($focused)
            .onAppear { focused = true }
            .onKeyPress(.space) { model.togglePause(); return .handled }
            .onKeyPress(.upArrow) { model.nudge(minutes: 1); return .handled }
            .onKeyPress(.downArrow) { model.nudge(minutes: -1); return .handled }
        }
    }
```

Ensure the closing brace of the struct still follows the `numerals(...)` helper (unchanged from Task 7).

- [ ] **Step 4: Wire the model into the controller**

In `Sources/TimeTimer/AppController.swift`:

Add properties:

```swift
    private let alertPlayer: AlertPlaying = SilentAlertPlayer()
    private(set) var viewModel: TimerViewModel?
```

In `setUpPanel()`, replace the throwaway hosting block from Task 7 with:

```swift
        let model = TimerViewModel(store: store, settings: settings, alert: alertPlayer)
        model.onSettingsChanged = { [weak self] new in
            guard let self else { return }
            self.settings = new
            self.persistSettings()
            self.applyWindowSettings()
        }
        self.viewModel = model

        let host = NSHostingView(rootView: ClockFaceView(model: model))
        host.frame = NSRect(origin: .zero, size: rect.size)
        panel.contentView = host
```

- [ ] **Step 5: Build**

Run: `swift build 2>&1 | tail -5`
Expected: `Build complete!`

- [ ] **Step 6: Run and verify manually**

Run: `swift run TimeTimer`
Expected, observe:
- Dragging around the face sets the red wedge, snapping to whole minutes; releasing starts an immediate countdown (wedge shrinks CCW toward 0/top).
- Click the face, press **space** → countdown pauses; press space again → resumes.
- **Up/Down arrows** add/remove a minute.
- Let a short timer run to zero → the wedge reaches empty and stops at zero (no negative). (No sound yet — Task 9. A bell should appear since `isAlerting` flips, though it won't pulse yet.)
Quit via the menu bar.

- [ ] **Step 7: Commit**

```bash
git add Sources/TimeTimer/AlertPlaying.swift Sources/TimeTimer/TimerViewModel.swift Sources/TimeTimer/ClockFaceView.swift Sources/TimeTimer/AppController.swift
git commit -m "feat: live timer view model with drag-to-set, pause, and arrow nudges"
```

---

### Task 9: Beep synthesiser, done-state flash, and click-to-silence

**Files:**
- Create: `Sources/TimeTimer/BeepPlayer.swift`
- Modify: `Sources/TimeTimer/TimerViewModel.swift`
- Modify: `Sources/TimeTimer/AppController.swift`

**Interfaces:**
- Consumes: `AlertPlaying` (Task 8).
- Produces:
  - `final class BeepPlayer: AlertPlaying` — synthesises an old-school "beep-beep … (pause)" couplet pattern repeated `count` times using AVAudioEngine, and drives an `onBeep` callback so the UI can pulse the bell.
  - `TimerViewModel` gains a brief face-flash flag `@Published var flash: Bool` set for ~0.4s on the done edge (independent of the beep setting), and pulses `alertPulse` from the player's `onBeep`.

- [ ] **Step 1: Write the beep synthesiser**

`Sources/TimeTimer/BeepPlayer.swift`:

```swift
import AVFoundation

/// Synthesises a digital-alarm couplet pattern: two short square-ish beeps,
/// a short gap, then a longer pause, repeated `count` times.
final class BeepPlayer: AlertPlaying {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let sampleRate = 44_100.0
    private let frequency = 880.0

    /// Called on the main actor roughly at each beep onset, to pulse UI.
    var onBeep: (() -> Void)?

    init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode,
                       format: AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1))
    }

    func play(count: Int) {
        stop()
        let n = max(1, count)
        guard let buffer = makeBuffer(couplets: n) else { return }
        do {
            if !engine.isRunning { try engine.start() }
            player.scheduleBuffer(buffer, at: nil, options: []) { }
            player.play()
            scheduleBeepPulses(count: n)
        } catch {
            NSLog("BeepPlayer engine start failed: \(error)")
        }
    }

    func stop() {
        player.stop()
    }

    // MARK: Buffer synthesis

    private let beep = 0.14      // seconds of tone
    private let innerGap = 0.10  // gap between the two beeps of a couplet
    private let outerPause = 0.55 // pause after each couplet

    private func coupletDuration() -> Double { beep * 2 + innerGap + outerPause }

    private func makeBuffer(couplets: Int) -> AVAudioPCMBuffer? {
        let total = coupletDuration() * Double(couplets)
        let frames = AVAudioFrameCount(total * sampleRate)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames
        let ptr = buffer.floatChannelData![0]

        func fill(from start: Double, duration: Double, on: Bool) {
            let s = Int(start * sampleRate)
            let e = min(Int((start + duration) * sampleRate), Int(frames))
            for i in s..<max(s, e) {
                if on {
                    let t = Double(i) / sampleRate
                    // Soft square: sign of sine, scaled, with a short attack/decay envelope.
                    let env = 0.5
                    ptr[i] = Float((sin(2 * .pi * frequency * t) >= 0 ? 1.0 : -1.0) * 0.28 * env)
                } else {
                    ptr[i] = 0
                }
            }
        }

        for c in 0..<couplets {
            let base = Double(c) * coupletDuration()
            fill(from: base, duration: beep, on: true)
            fill(from: base + beep + innerGap, duration: beep, on: true)
        }
        return buffer
    }

    private func scheduleBeepPulses(count: Int) {
        for c in 0..<count {
            let delay = Double(c) * coupletDuration()
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.onBeep?()
            }
        }
    }
}
```

- [ ] **Step 2: Add flash + pulse to the view model**

In `Sources/TimeTimer/TimerViewModel.swift`, add a published property near the others:

```swift
    @Published var flash: Bool = false
```

In `tick()`, replace the done-edge block with one that always flashes and always pulses on beep:

```swift
        if state.tick(now: now) { // edge into done
            store.saveRunningEndDate(nil)
            triggerFlash()
            if settings.beepEnabled {
                isAlerting = true
                alert.play(count: settings.beepCount)
            }
        }
```

Add these methods:

```swift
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
```

- [ ] **Step 3: Render the flash and swap in the real player**

In `Sources/TimeTimer/ClockFaceView.swift`, add a flash overlay just before `.contentShape(Circle())` (inside the `ZStack`):

```swift
                if model.flash {
                    Circle()
                        .fill(Color.white.opacity(0.85))
                        .frame(width: side, height: side)
                        .position(center)
                }
```

In `Sources/TimeTimer/AppController.swift`, change the alert player property and wire its callback. Replace the `alertPlayer` property line with:

```swift
    private let alertPlayer = BeepPlayer()
```

After creating `model` in `setUpPanel()` (before hosting), add:

```swift
        alertPlayer.onBeep = { [weak model] in model?.pulseBell() }
```

- [ ] **Step 4: Build**

Run: `swift build 2>&1 | tail -5`
Expected: `Build complete!`

- [ ] **Step 5: Run and verify manually**

Run: `swift run TimeTimer`
Expected, observe:
- Drag to a ~4-second sliver (drag just past the 0 mark for a tiny wedge) and let it run out.
- At zero: the face **flashes white briefly**, a **bell** appears in the center, and you hear **"beep-beep … beep-beep …"** couplets, five times by default; the bell **pulses** with each couplet.
- Click the bell → sound stops immediately and the timer resets to idle.
Quit via the menu bar.

- [ ] **Step 6: Commit**

```bash
git add Sources/TimeTimer/BeepPlayer.swift Sources/TimeTimer/TimerViewModel.swift Sources/TimeTimer/ClockFaceView.swift Sources/TimeTimer/AppController.swift
git commit -m "feat: synthesised beep couplets, done flash, and click-to-silence bell"
```

---

### Task 10: Status menu and right-click context menu (toggles + resize)

**Files:**
- Create: `Sources/TimeTimer/MenuBuilder.swift`
- Modify: `Sources/TimeTimer/AppController.swift`
- Modify: `Sources/TimeTimer/ClockFaceView.swift`

**Interfaces:**
- Consumes: `AppController.settings`, `applyWindowSettings()`, `persistSettings()`, `viewModel`, `panel`.
- Produces:
  - `AppController` gains action methods: `toggleAlwaysOnTop()`, `toggleFloatOverFullscreen()`, `toggleBeep()`, `setBeepCount(_:)`, `resizePanel(to side: CGFloat)`, `toggleVisibility()`, `resetTimer()`. Each mutates `settings`, persists, and applies.
  - `MenuBuilder.statusMenu(controller:) -> NSMenu` builds the full menu with checkmarks reflecting current settings, rebuilt each time it opens (via `NSMenuDelegate.menuNeedsUpdate`).
  - `ClockFaceView` gains a SwiftUI `.contextMenu` mirroring the key toggles and resize presets, backed by closures the controller supplies.

- [ ] **Step 1: Give the view model settings-toggle closures**

In `Sources/TimeTimer/TimerViewModel.swift`, add closures the context menu calls (wired by the controller), and expose current settings for checkmarks:

```swift
    var onToggleAlwaysOnTop: (() -> Void)?
    var onToggleFloatOverFullscreen: (() -> Void)?
    var onToggleBeep: (() -> Void)?
    var onResize: ((CGFloat) -> Void)?

    var currentSettingsSnapshot: TimerSettings { settings }
```

- [ ] **Step 2: Add controller action methods**

In `Sources/TimeTimer/AppController.swift`, add:

```swift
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
        var frame = panel.frame
        let delta = side - frame.size.width
        frame.size = CGSize(width: side, height: side)
        frame.origin.y -= delta // keep top-left stable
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

    private func captureFrame() {
        guard let panel else { return }
        let f = panel.frame
        settings.windowFrame = FrameRect(x: f.origin.x, y: f.origin.y,
                                         width: f.size.width, height: f.size.height)
    }

    /// Persist settings, push them into the view model, and re-apply to the window.
    private func applyAll() {
        persistSettings()
        viewModel?.updateSettings(settings)
        applyWindowSettings()
    }
```

Wire the view model closures in `setUpPanel()` right after assigning `self.viewModel = model`:

```swift
        model.onToggleAlwaysOnTop = { [weak self] in self?.toggleAlwaysOnTop() }
        model.onToggleFloatOverFullscreen = { [weak self] in self?.toggleFloatOverFullscreen() }
        model.onToggleBeep = { [weak self] in self?.toggleBeep() }
        model.onResize = { [weak self] side in self?.resizePanel(to: side) }
```

Persist the window frame when the user finishes dragging the panel. In `setUpPanel()`, after `panel.makeKeyAndOrderFront(nil)`, add an observer:

```swift
        NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: panel, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.captureFrame()
                self?.persistSettings()
            }
        }
```

- [ ] **Step 3: Build the status menu**

`Sources/TimeTimer/MenuBuilder.swift`:

```swift
import AppKit

@MainActor
final class MenuBuilder: NSObject, NSMenuDelegate {
    private weak var controller: AppController?

    init(controller: AppController) {
        self.controller = controller
    }

    func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        rebuild(menu)
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        rebuild(menu)
    }

    private func rebuild(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let c = controller else { return }
        let s = c.settings

        add(menu, "Show / Hide Timer", #selector(toggleVisibility))
        menu.addItem(.separator())

        add(menu, "Always on Top", #selector(toggleAlwaysOnTop), on: s.alwaysOnTop)
        add(menu, "Float over Fullscreen Apps", #selector(toggleFloat), on: s.floatOverFullscreen)
        menu.addItem(.separator())

        add(menu, "Beep When Done", #selector(toggleBeep), on: s.beepEnabled)
        let countItem = NSMenuItem(title: "Beep Count", action: nil, keyEquivalent: "")
        let countMenu = NSMenu()
        for n in [3, 5, 7, 10] {
            let it = NSMenuItem(title: "\(n)", action: #selector(setBeepCount(_:)), keyEquivalent: "")
            it.target = self
            it.tag = n
            it.state = (s.beepCount == n) ? .on : .off
            countMenu.addItem(it)
        }
        countItem.submenu = countMenu
        menu.addItem(countItem)
        menu.addItem(.separator())

        let sizeItem = NSMenuItem(title: "Window Size", action: nil, keyEquivalent: "")
        let sizeMenu = NSMenu()
        for (label, side) in [("Small", 220.0), ("Medium", 300.0), ("Large", 420.0)] {
            let it = NSMenuItem(title: label, action: #selector(resize(_:)), keyEquivalent: "")
            it.target = self
            it.representedObject = side
            sizeMenu.addItem(it)
        }
        sizeItem.submenu = sizeMenu
        menu.addItem(sizeItem)
        menu.addItem(.separator())

        add(menu, "Launch at Login", #selector(toggleLogin), on: s.launchAtLogin)
        add(menu, "Reset Timer", #selector(resetTimer))
        menu.addItem(.separator())
        add(menu, "Quit Time Timer", #selector(quit), key: "q")
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector,
                     on: Bool? = nil, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        if let on { item.state = on ? .on : .off }
        menu.addItem(item)
        return item
    }

    @objc private func toggleVisibility() { controller?.toggleVisibility() }
    @objc private func toggleAlwaysOnTop() { controller?.toggleAlwaysOnTop() }
    @objc private func toggleFloat() { controller?.toggleFloatOverFullscreen() }
    @objc private func toggleBeep() { controller?.toggleBeep() }
    @objc private func setBeepCount(_ sender: NSMenuItem) { controller?.setBeepCount(sender.tag) }
    @objc private func resize(_ sender: NSMenuItem) {
        if let side = sender.representedObject as? Double { controller?.resizePanel(to: side) }
    }
    @objc private func toggleLogin() { controller?.toggleLaunchAtLogin() }
    @objc private func resetTimer() { controller?.resetTimer() }
    @objc private func quit() { NSApplication.shared.terminate(nil) }
}
```

Note: `toggleLaunchAtLogin()` is implemented in Task 12; add a temporary stub now so this compiles. In `AppController.swift` add:

```swift
    func toggleLaunchAtLogin() {
        settings.launchAtLogin.toggle()
        persistSettings()
        // Real SMAppService registration added in Task 12.
    }
```

- [ ] **Step 4: Use the menu builder for the status item**

In `Sources/TimeTimer/AppController.swift`, add a stored property:

```swift
    private var menuBuilder: MenuBuilder?
```

Replace the placeholder menu in `setUpStatusItem()` with:

```swift
        let builder = MenuBuilder(controller: self)
        item.menu = builder.makeMenu()
        menuBuilder = builder
```

- [ ] **Step 5: Add the SwiftUI context menu to the face**

In `Sources/TimeTimer/ClockFaceView.swift`, add a `.contextMenu` after `.onKeyPress(.downArrow)`:

```swift
            .contextMenu {
                Button(model.currentSettingsSnapshot.alwaysOnTop ? "✓ Always on Top" : "Always on Top") {
                    model.onToggleAlwaysOnTop?()
                }
                Button(model.currentSettingsSnapshot.floatOverFullscreen ? "✓ Float over Fullscreen" : "Float over Fullscreen") {
                    model.onToggleFloatOverFullscreen?()
                }
                Button(model.currentSettingsSnapshot.beepEnabled ? "✓ Beep When Done" : "Beep When Done") {
                    model.onToggleBeep?()
                }
                Divider()
                Menu("Window Size") {
                    Button("Small") { model.onResize?(220) }
                    Button("Medium") { model.onResize?(300) }
                    Button("Large") { model.onResize?(420) }
                }
                Divider()
                Button("Reset") { model.reset() }
            }
```

- [ ] **Step 6: Build**

Run: `swift build 2>&1 | tail -5`
Expected: `Build complete!`

- [ ] **Step 7: Run and verify manually**

Run: `swift run TimeTimer`
Expected, observe:
- Menu-bar icon menu shows all toggles with checkmarks reflecting state; toggling "Always on Top" off drops the window below others; toggling "Beep When Done" and choosing a Beep Count changes the alarm; "Window Size" presets resize the face; "Reset Timer" clears it; "Show / Hide Timer" hides/shows the face.
- Right-clicking the face shows the context menu with the same core toggles + sizes + Reset.
- Move the window, quit, relaunch → it reappears at the same position/size (frame persistence).
Quit via the menu bar.

- [ ] **Step 8: Commit**

```bash
git add Sources/TimeTimer/MenuBuilder.swift Sources/TimeTimer/AppController.swift Sources/TimeTimer/ClockFaceView.swift Sources/TimeTimer/TimerViewModel.swift
git commit -m "feat: status + context menus for toggles, beep count, and resize"
```

---

### Task 11: Persistence integration check (running-timer restore)

**Files:**
- Modify: `Sources/TimeTimer/AppController.swift` (only if a gap is found)

**Interfaces:**
- Consumes: everything already wired. This task has **no new production code by default** — it verifies the end-to-end persistence contract and fixes any gap found.

- [ ] **Step 1: Verify running-timer restore end-to-end**

Run: `swift run TimeTimer`
- Drag to a ~2-minute timer, let it count for a few seconds, then quit via the menu bar.
- Immediately relaunch: `swift run TimeTimer`
Expected: the timer **resumes** with roughly the correct remaining time (computed from the stored end-date), wedge continuing to shrink.

- [ ] **Step 2: Verify no retroactive alarm**

Run: `swift run TimeTimer`
- Drag to a ~1-minute timer and quit immediately.
- Wait 70 seconds, then relaunch.
Expected: the face shows the **done state (empty, bell present) with NO beep** — the deadline passed while quit, so `restorePhase` returned `.done` and no alarm fires. Clicking the bell resets it.

- [ ] **Step 3: Verify settings persistence**

Run: `swift run TimeTimer`
- Turn "Beep When Done" off, set Beep Count to 3, resize to Large, quit, relaunch.
Expected: all three settings are remembered.

- [ ] **Step 4: If any check failed, fix and note it**

If restore/settings are wrong, the defect is almost certainly in `TimerViewModel.init` (phase restore), `persistRunning()`, or `applyAll()`. Fix inline, re-run the failing check until it passes. If all three checks passed on the first try, record that in the commit message and make an empty commit to mark the verification:

```bash
git commit --allow-empty -m "test: verify running-timer restore, no retro alarm, settings persistence"
```

---

### Task 12: Launch at login (SMAppService)

**Files:**
- Create: `Sources/TimeTimer/LoginItemManager.swift`
- Modify: `Sources/TimeTimer/AppController.swift`

**Interfaces:**
- Consumes: `AppController.settings.launchAtLogin`.
- Produces:
  - `enum LoginItemManager { static func setEnabled(_ enabled: Bool); static var isEnabled: Bool }` wrapping `SMAppService.mainApp`.
  - `AppController.toggleLaunchAtLogin()` now calls `LoginItemManager` and reconciles `settings.launchAtLogin` with the real registration state.

- [ ] **Step 1: Write the login-item wrapper**

`Sources/TimeTimer/LoginItemManager.swift`:

```swift
import ServiceManagement
import Foundation

enum LoginItemManager {
    static var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    /// Registers/unregisters the app as a login item. Only effective when
    /// running from a proper `.app` bundle (see Task 14); a no-op-ish call
    /// from `swift run` may throw, which we log and ignore.
    static func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
        } catch {
            NSLog("LoginItemManager.setEnabled(\(enabled)) failed: \(error)")
        }
    }
}
```

- [ ] **Step 2: Use it in the controller**

In `Sources/TimeTimer/AppController.swift`, replace the stubbed `toggleLaunchAtLogin()` from Task 10 with:

```swift
    func toggleLaunchAtLogin() {
        let desired = !settings.launchAtLogin
        LoginItemManager.setEnabled(desired)
        // Reconcile with the actual system state (may differ if registration failed).
        settings.launchAtLogin = LoginItemManager.isEnabled
        persistSettings()
        viewModel?.updateSettings(settings)
    }
```

Also reconcile at launch so the menu checkmark reflects reality. In `start()`, after `setUpPanel()`, add:

```swift
        settings.launchAtLogin = LoginItemManager.isEnabled
        persistSettings()
```

- [ ] **Step 3: Build**

Run: `swift build 2>&1 | tail -5`
Expected: `Build complete!`

- [ ] **Step 4: Run and verify (full verification deferred to Task 14)**

Run: `swift run TimeTimer`
Expected: toggling "Launch at Login" in the menu does not crash; from `swift run` the checkmark may stay off (registration only works from a bundled `.app`). Real verification happens in Task 14 with the built app.
Quit via the menu bar.

- [ ] **Step 5: Commit**

```bash
git add Sources/TimeTimer/LoginItemManager.swift Sources/TimeTimer/AppController.swift
git commit -m "feat: launch-at-login via SMAppService"
```

---

### Task 13: Global hotkey to toggle visibility

**Files:**
- Create: `Sources/TimeTimer/GlobalHotKey.swift`
- Modify: `Sources/TimeTimer/AppController.swift`

**Interfaces:**
- Consumes: `AppController.toggleVisibility()`.
- Produces:
  - `final class GlobalHotKey` registering a system-wide hotkey via Carbon `RegisterEventHotKey`, calling an `onFire` closure. Default combo: **⌥⌘T** (option+command+T).
  - `AppController` owns a `GlobalHotKey` and registers it in `start()`.

- [ ] **Step 1: Write the Carbon hotkey wrapper**

`Sources/TimeTimer/GlobalHotKey.swift`:

```swift
import Carbon.HIToolbox
import AppKit

/// Registers a single system-wide hotkey using the Carbon Hot Key API.
/// Works without Accessibility permissions.
final class GlobalHotKey {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandler: EventHandlerRef?
    private let onFire: () -> Void

    /// keyCode/modifiers use Carbon virtual key codes and modifier masks.
    /// Default: option+command+T. (kVK_ANSI_T == 17)
    init(keyCode: UInt32 = 17,
         modifiers: UInt32 = UInt32(optionKey | cmdKey),
         onFire: @escaping () -> Void) {
        self.onFire = onFire
        register(keyCode: keyCode, modifiers: modifiers)
    }

    private func register(keyCode: UInt32, modifiers: UInt32) {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData -> OSStatus in
            guard let userData else { return noErr }
            let me = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
            DispatchQueue.main.async { me.onFire() }
            return noErr
        }, 1, &eventType, selfPtr, &eventHandler)

        var hotKeyID = EventHotKeyID(signature: OSType(0x54544D52), id: 1) // 'TTMR'
        RegisterEventHotKey(keyCode, modifiers, hotKeyID,
                            GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    deinit {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        if let eventHandler { RemoveEventHandler(eventHandler) }
    }
}
```

- [ ] **Step 2: Register it in the controller**

In `Sources/TimeTimer/AppController.swift`, add a property:

```swift
    private var hotKey: GlobalHotKey?
```

At the end of `start()`, add:

```swift
        hotKey = GlobalHotKey { [weak self] in self?.toggleVisibility() }
```

- [ ] **Step 3: Build**

Run: `swift build 2>&1 | tail -5`
Expected: `Build complete!`

- [ ] **Step 4: Run and verify manually**

Run: `swift run TimeTimer`
Expected, observe:
- Switch focus to another app, then press **⌥⌘T** → the timer window hides; press again → it reappears. Works regardless of which app is frontmost.
Quit via the menu bar.

- [ ] **Step 5: Commit**

```bash
git add Sources/TimeTimer/GlobalHotKey.swift Sources/TimeTimer/AppController.swift
git commit -m "feat: global hotkey (opt-cmd-T) to toggle timer visibility"
```

---

### Task 14: Package as a distributable `.app` bundle

**Files:**
- Create: `Resources/Info.plist`
- Create: `Scripts/build-app.sh`
- Create: `README.md`

**Interfaces:**
- Consumes: the release build product `TimeTimer`.
- Produces: `TimeTimer.app` assembled under `build/`, ad-hoc code-signed, with `LSUIElement=true`; a documented install step.

- [ ] **Step 1: Write the Info.plist**

`Resources/Info.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>TimeTimer</string>
    <key>CFBundleDisplayName</key>
    <string>Time Timer</string>
    <key>CFBundleIdentifier</key>
    <string>com.lewisdavies.timetimer</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleExecutable</key>
    <string>TimeTimer</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
```

- [ ] **Step 2: Write the build script**

`Scripts/build-app.sh`:

```bash
#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/build/TimeTimer.app"
BIN_NAME="TimeTimer"

echo "==> Building release binary"
swift build -c release --package-path "$ROOT"
BIN_PATH="$(swift build -c release --package-path "$ROOT" --show-bin-path)/$BIN_NAME"

echo "==> Assembling app bundle at $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
mkdir -p "$APP/Contents/Resources"
cp "$BIN_PATH" "$APP/Contents/MacOS/$BIN_NAME"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"

echo "==> Ad-hoc code signing"
codesign --force --deep --sign - "$APP"

echo "==> Done: $APP"
echo "    Install with: cp -R \"$APP\" /Applications/"
```

- [ ] **Step 3: Make it executable and run it**

Run: `chmod +x Scripts/build-app.sh`
Run: `./Scripts/build-app.sh 2>&1 | tail -15`
Expected: ends with `Done: .../build/TimeTimer.app`.

- [ ] **Step 4: Launch the bundled app and verify full behavior**

Run: `open build/TimeTimer.app`
Expected, observe:
- Menu-bar icon appears, no Dock icon.
- Full flow works: drag-to-set, countdown, pause (space), arrow nudge, beep + flash + bell at zero, always-on-top over fullscreen, context/status menus, global hotkey.
- Toggle **Launch at Login** on; confirm it appears in System Settings ▸ General ▸ Login Items (this now works because it's a real bundle). Toggle it off again to leave your machine as you found it (unless you want it on).

- [ ] **Step 5: Install to /Applications**

Run: `cp -R build/TimeTimer.app /Applications/`
Expected: `Time Timer` launchable from /Applications and Spotlight.

- [ ] **Step 6: Write the README**

`README.md`:

```markdown
# Time Timer (macOS)

A personal, always-on-top visual countdown timer modelled on the physical
[Time Timer](https://www.timetimer.com/): a red disk that shrinks as time
elapses. Menu-bar utility, no Dock icon.

## Build

    ./Scripts/build-app.sh
    cp -R build/TimeTimer.app /Applications/

Requires Xcode command-line tools and macOS 14+.

## Use

- **Set:** drag around the face (snaps to whole minutes); release to start.
- **Pause/resume:** Space. **Nudge:** Up/Down arrows (±1 min).
- **Silence alarm:** click the bell in the center.
- **Toggles** (always-on-top, float-over-fullscreen, beep + count, window
  size, launch-at-login): menu-bar icon or right-click the face.
- **Show/Hide:** ⌥⌘T (global) or the menu-bar item.

## Develop

    swift test          # runs the TimeTimerCore unit tests
    swift run TimeTimer # runs the app from source (login-item toggle needs the bundled .app)
```

- [ ] **Step 7: Final full test run and commit**

Run: `swift test 2>&1 | tail -10`
Expected: all core tests PASS.

```bash
git add Resources/Info.plist Scripts/build-app.sh README.md
git commit -m "build: package TimeTimer.app bundle with LSUIElement + install docs"
```

---

## Self-Review

**Spec coverage:**
- Native Swift/SwiftUI + AppKit, macOS 14+ → Task 1 (`Package.swift`), Tasks 5–13.
- Menu-bar utility, no Dock icon (LSUIElement) → Task 5 (`.accessory`) + Task 14 (`LSUIElement`).
- Frameless circular floating always-on-top window → Task 6.
- Float over fullscreen (default on, toggle) → Task 6 + Task 10.
- 60-minute calibrated face, numerals/ticks → Task 7 (`faceSpan = 3600`).
- Drag-to-set, 1-min snap, live adjust, arrow nudge, spacebar pause → Task 8.
- Immediate start on release → Task 8 (`updateDrag` sets running; `commitDrag`).
- Hard-stop at zero → Task 3 (`remaining` clamps; `tick` → done).
- Beep couplets, configurable count (default 5), custom synth (not system sound) → Task 9.
- Center bell icon, click-to-silence, done-flash → Task 9.
- Single timer, architected for multiples (value-type core, no singletons) → Tasks 3, 8.
- Persistence: settings + last duration + running end-date restore, no retro alarm → Tasks 4, 11.
- Window position/size remembered → Tasks 6, 10.
- Launch at login toggle (default off) → Task 12.
- Global hotkey → Task 13.
- Local signing, drag to /Applications, no Developer Program → Task 14.

No gaps found.

**Placeholder scan:** No `TBD`/`handle edge cases`/uncoded steps; the two intentional stubs (`SilentAlertPlayer` in Task 8, `toggleLaunchAtLogin` in Task 10) are explicitly replaced in Tasks 9 and 12 respectively and noted as such.

**Type consistency:** `TimerState`/`TimerPhase`/`ClockGeometry.fraction`/`SettingsStore.restorePhase`/`TimerSettings` signatures are defined in Tasks 2–4 and consumed with matching names in Tasks 8–12. `AppController` methods (`applyWindowSettings`, `persistSettings`, `toggleAlwaysOnTop`, `resizePanel`, `toggleLaunchAtLogin`, `toggleVisibility`) are referenced by `MenuBuilder`/`TimerViewModel` with consistent names. `AlertPlaying` protocol is implemented by both `SilentAlertPlayer` and `BeepPlayer`.
