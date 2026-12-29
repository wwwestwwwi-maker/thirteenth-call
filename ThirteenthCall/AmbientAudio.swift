import AVFoundation
import Foundation

/// Procedural horror ambience: a low hum with slow swells and rare,
/// detuned bell tones. No audio files needed - a 12 second buffer is
/// generated in code and looped.
final class AmbientAudio {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var started = false

    func start(muted: Bool) {
        guard !started else {
            setMuted(muted)
            return
        }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        guard let buffer = Self.makeBuffer() else { return }
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: buffer.format)
        player.volume = muted ? 0 : 0.55
        do {
            try engine.start()
        } catch {
            return
        }
        player.scheduleBuffer(buffer, at: nil, options: [.loops], completionHandler: nil)
        player.play()
        started = true
    }

    func setMuted(_ muted: Bool) {
        player.volume = muted ? 0 : 0.55
    }

    private static func makeBuffer() -> AVAudioPCMBuffer? {
        let sampleRate = 44100.0
        let seconds = 12.0
        let frames = AVAudioFrameCount(sampleRate * seconds)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let channel = buffer.floatChannelData?[0] else {
            return nil
        }
        buffer.frameLength = frames

        // Bell strikes inside the loop: (time, frequency). Minor, detuned.
        let bells: [(Double, Double)] = [(1.2, 392.0), (4.7, 311.1), (8.3, 466.2), (10.6, 392.0)]
        var noiseState: Float = 0
        var seed: UInt32 = 22222

        for frame in 0..<Int(frames) {
            let t = Double(frame) / sampleRate
            // Low hum: 55 Hz + fifth, breathing slowly.
            let swell = 0.65 + 0.35 * sin(2.0 * Double.pi * t / seconds)
            var sample = 0.16 * swell * sin(2.0 * Double.pi * 55.0 * t)
            sample += 0.07 * swell * sin(2.0 * Double.pi * 82.4 * t)
            sample += 0.03 * sin(2.0 * Double.pi * 110.0 * t + 0.7 * sin(2.0 * Double.pi * t / 3.0))

            // Bells with inharmonic partials and long decay.
            for (start, freq) in bells where t >= start {
                let dt = t - start
                let decay = exp(-dt * 1.4)
                if decay > 0.001 {
                    sample += 0.10 * decay * sin(2.0 * Double.pi * freq * dt)
                    sample += 0.05 * decay * sin(2.0 * Double.pi * freq * 2.76 * dt)
                    sample += 0.02 * decay * sin(2.0 * Double.pi * freq * 5.4 * dt)
                }
            }

            // Faint smoothed noise, like distant rain / tape hiss.
            seed = seed &* 1664525 &+ 1013904223
            let white = Float(Int32(bitPattern: seed)) / Float(Int32.max)
            noiseState += 0.02 * (white - noiseState)
            sample += Double(noiseState) * 0.012

            channel[frame] = Float(max(-0.9, min(0.9, sample)))
        }
        return buffer
    }
}
