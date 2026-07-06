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
