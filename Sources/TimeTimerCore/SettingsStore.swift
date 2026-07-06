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
