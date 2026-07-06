import XCTest
import CoreGraphics
@testable import FocusDialCore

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
