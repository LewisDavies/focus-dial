import AppKit

/// Plays a built-in macOS alert sound (from `/System/Library/Sounds`) a number
/// of times with a short gap, replacing the harsher synthesised beep.
final class SystemSoundPlayer: NSObject, AlertPlaying {
    /// Name of the system sound, e.g. "Ping" (see `SystemSoundPlayer.available`).
    var soundName: String = "Ping"

    /// Called on the main queue at each repeat onset, to pulse the bell UI.
    var onBeep: (() -> Void)?

    /// The 14 sounds macOS ships in /System/Library/Sounds.
    static let available = [
        "Basso", "Blow", "Bottle", "Frog", "Funk", "Glass", "Hero",
        "Morse", "Ping", "Pop", "Purr", "Sosumi", "Submarine", "Tink",
    ]

    private var generation = 0
    private var sound: NSSound?
    private let gap = 0.0

    func play(count: Int) {
        stop()
        generation += 1
        let gen = generation
        let n = max(1, count)
        let snd = NSSound(named: soundName) ?? NSSound(named: "Ping")
        sound = snd
        let interval = (snd?.duration ?? 0.5) + gap
        for i in 0..<n {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * interval) { [weak self] in
                guard let self, self.generation == gen else { return }
                self.sound?.stop()
                self.sound?.play()
                self.onBeep?()
            }
        }
    }

    func stop() {
        generation += 1 // cancels any pending repeats
        sound?.stop()
    }
}
