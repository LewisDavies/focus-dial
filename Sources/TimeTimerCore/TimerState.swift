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
