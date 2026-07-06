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
