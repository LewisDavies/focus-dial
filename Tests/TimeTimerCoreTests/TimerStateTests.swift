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
