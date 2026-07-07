import XCTest
@testable import FocusDialCore

final class SettingsStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "test.focusdial.\(UUID().uuidString)"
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
        XCTAssertEqual(s.beepCount, 3)
        XCTAssertFalse(s.launchAtLogin)
        XCTAssertEqual(s.lastDuration, 25 * 60)
        XCTAssertNil(s.windowFrame)
    }

    func testDefaultAlertSoundIsPing() {
        XCTAssertEqual(TimerSettings().alertSound, "Ping")
    }

    func testDefaultLabelIsEmpty() {
        XCTAssertEqual(TimerSettings().label, "")
    }

    func testLenientDecodeKeepsOtherSettingsWhenFieldMissing() throws {
        // Simulate settings saved by an older build that lacked newer keys.
        let json = """
        {"alwaysOnTop":true,"floatOverFullscreen":true,"beepEnabled":false,\
        "beepCount":7,"launchAtLogin":false,"lastDuration":1500}
        """
        let decoded = try JSONDecoder().decode(TimerSettings.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.alertSound, "Ping")   // new field falls back to default
        XCTAssertEqual(decoded.label, "")             // new field falls back to default
        XCTAssertEqual(decoded.beepCount, 7)          // existing settings preserved
        XCTAssertFalse(decoded.beepEnabled)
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
