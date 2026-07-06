import AVFoundation

/// Synthesises a digital-alarm couplet pattern: two short square-ish beeps,
/// a short gap, then a longer pause, repeated `count` times.
final class BeepPlayer: AlertPlaying {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let sampleRate = 44_100.0
    private let frequency = 880.0

    /// Called on the main queue roughly at each couplet onset, to pulse UI.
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

    private let beep = 0.14       // seconds of tone
    private let innerGap = 0.10   // gap between the two beeps of a couplet
    private let outerPause = 0.55 // pause after each couplet

    private func coupletDuration() -> Double { beep * 2 + innerGap + outerPause }

    private func makeBuffer(couplets: Int) -> AVAudioPCMBuffer? {
        let total = coupletDuration() * Double(couplets)
        let frames = AVAudioFrameCount(total * sampleRate)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        buffer.frameLength = frames
        let ptr = buffer.floatChannelData![0]

        func fill(from start: Double, duration: Double) {
            let s = Int(start * sampleRate)
            let e = min(Int((start + duration) * sampleRate), Int(frames))
            guard s < e else { return }
            for i in s..<e {
                let t = Double(i) / sampleRate
                // Soft square: sign of a sine, scaled to a comfortable level.
                ptr[i] = Float((sin(2 * .pi * frequency * t) >= 0 ? 1.0 : -1.0) * 0.22)
            }
        }

        for c in 0..<couplets {
            let base = Double(c) * coupletDuration()
            fill(from: base, duration: beep)
            fill(from: base + beep + innerGap, duration: beep)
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
