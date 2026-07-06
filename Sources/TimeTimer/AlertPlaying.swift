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
