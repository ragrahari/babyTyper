import AVFoundation

/// Background tracks, generated in code so there are no audio files to ship or license.
enum MusicTrack: String, CaseIterable {
    case off, dreamy, musicBox, ocean

    var title: String {
        switch self {
        case .off: "Off"
        case .dreamy: "Dreamy"
        case .musicBox: "Music box"
        case .ocean: "Ocean waves"
        }
    }

    static let sampleRate = 44_100.0
    static let seconds = 32.0

    /// Left and right samples of a loop whose end runs smoothly into its start.
    func render() -> (left: [Float], right: [Float]) {
        var loop = LoopBuffer(frames: Int(Self.sampleRate * Self.seconds))
        switch self {
        case .off: break
        case .dreamy: loop.addPads(level: 1)
        case .musicBox:
            loop.addPads(level: 0.35)
            loop.addMusicBox()
        case .ocean: loop.addWaves()
        }
        loop.matchLoudness()
        return (loop.left, loop.right)
    }
}

private struct LoopBuffer {
    var left: [Float]
    var right: [Float]
    private let rate = MusicTrack.sampleRate

    // C, A minor, F, G: MIDI note numbers, 8 seconds each.
    private let chords = [[48, 55, 60, 64], [45, 52, 60, 64], [41, 53, 57, 60], [43, 50, 59, 62]]

    init(frames: Int) {
        left = Array(repeating: 0, count: frames)
        right = left
    }

    private func frequency(_ note: Int) -> Double { 440 * pow(2, Double(note - 69) / 12) }

    /// Adds a sound that may run past the end; the rest wraps to the start of the loop.
    private mutating func add(at start: Double, lasting: Double, _ sample: (Double) -> (Double, Double)) {
        let first = Int(start * rate)
        for i in 0..<Int(lasting * rate) {
            let (l, r) = sample(Double(i) / rate)
            let frame = (first + i) % left.count
            left[frame] += Float(l)
            right[frame] += Float(r)
        }
    }

    /// Slow chords that swell and fade into each other.
    mutating func addPads(level: Double) {
        let length = 13.0
        for (index, chord) in chords.enumerated() {
            for note in chord {
                let w = 2 * .pi * frequency(note)
                add(at: Double(index) * 8, lasting: length) { t in
                    let swell = pow(sin(.pi * t / length), 2) * level * 0.2
                    let soft = sin(2 * w * t) * 0.12
                    return (swell * (sin(w * 0.9985 * t) + soft), swell * (sin(w * 1.0015 * t) + soft))
                }
            }
        }
    }

    /// Gentle plucked notes from the same chords, with rests.
    mutating func addMusicBox() {
        let pattern: [Int?] = [0, nil, 2, 3, nil, 1, 2, nil, 3, nil, 1, nil, 2, nil, nil, nil]
        for (index, chord) in chords.enumerated() {
            for (step, pick) in pattern.enumerated() {
                guard let pick else { continue }
                let w = 2 * .pi * frequency(chord[pick] + 24)
                let pan = step.isMultiple(of: 2) ? 0.4 : 0.6
                add(at: Double(index) * 8 + Double(step) * 0.5, lasting: 4) { t in
                    let attack = min(1, t / 0.006)
                    let ending = min(1, (4 - t) / 0.2)
                    let tone = sin(w * t) * exp(-1.6 * t) + 0.12 * sin(3 * w * t) * exp(-6 * t)
                    let value = tone * attack * ending * 0.3
                    return (value * (1 - pan) * 2, value * pan * 2)
                }
            }
        }
    }

    /// Soft filtered noise that rises and falls like surf.
    mutating func addWaves() {
        let frames = left.count
        let blend = Int(rate * 2)
        let heights = [1.0, 0.7, 0.9, 0.6]
        for channel in 0..<2 {
            var seed: UInt64 = channel == 0 ? 0x1234_5678 : 0x8765_4321
            var deep = 0.0, bright = 0.0
            var noise = [(deep: Double, bright: Double)]()
            noise.reserveCapacity(frames + blend)
            for _ in 0..<(frames + blend) {
                seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
                let white = Double(Int64(bitPattern: seed)) / Double(Int64.max)
                deep += 0.035 * (white - deep)
                bright += 0.16 * (white - bright)
                noise.append((deep, bright))
            }
            for i in 0..<frames {
                var (d, b) = noise[i]
                if i < blend {
                    // Fade from the noise that follows the loop's end into its start.
                    let x = Double(i) / Double(blend) * .pi / 2
                    let tail = noise[frames + i]
                    d = d * sin(x) + tail.deep * cos(x)
                    b = b * sin(x) + tail.bright * cos(x)
                }
                let t = Double(i) / rate
                let swell = pow(0.5 - 0.5 * cos(2 * .pi * t / 8), 1.5) * heights[Int(t / 8) % 4]
                let value = Float(d * (0.35 + swell) + b * swell * swell * 0.35)
                if channel == 0 { left[i] = value } else { right[i] = value }
            }
        }
    }

    /// Makes every track equally loud, without clipping.
    mutating func matchLoudness() {
        var peak: Float = 0, sum = 0.0
        for value in left + right {
            peak = max(peak, abs(value))
            sum += Double(value * value)
        }
        guard peak > 0 else { return }
        let rms = Float((sum / Double(left.count * 2)).squareRoot())
        let gain = min(0.12 / rms, 0.9 / peak)
        for i in left.indices {
            left[i] *= gain
            right[i] *= gain
        }
    }
}

/// Plays one track in a loop.
final class MusicPlayer {
    /// Slider position (0 to 1) for a first launch: faint, about 27 dB below the spoken words.
    static let defaultLevel = 0.5

    /// Squared, because ears hear loudness that way: the slider then feels even.
    static func volume(level: Double) -> Float { Float(0.25 * level * level) }

    private var level = defaultLevel

    private var player: AVAudioPlayer?
    private var wanted = MusicTrack.off

    func play(_ track: MusicTrack, level: Double) {
        stop()
        self.level = level
        wanted = track
        guard track != .off else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let data = Self.wav(track.render())
            DispatchQueue.main.async {
                // The choice may have changed while this track was being made.
                guard let self, self.wanted == track, self.player == nil else { return }
                self.player = try? AVAudioPlayer(data: data)
                self.player?.numberOfLoops = -1
                self.player?.volume = 0
                self.player?.play()
                self.player?.setVolume(Self.volume(level: self.level), fadeDuration: 2)
            }
        }
    }

    /// Changes the volume of the track that is playing, or about to.
    func setLevel(_ level: Double) {
        self.level = level
        player?.setVolume(Self.volume(level: level), fadeDuration: 0.1)
    }

    var isPlaying: Bool { wanted != .off }

    func stop() {
        wanted = .off
        player?.stop()
        player = nil
    }

    static func wav(_ audio: (left: [Float], right: [Float])) -> Data {
        var samples = [Int16]()
        samples.reserveCapacity(audio.left.count * 2)
        for (l, r) in zip(audio.left, audio.right) {
            samples.append(Int16(max(-1, min(1, l)) * 32_767).littleEndian)
            samples.append(Int16(max(-1, min(1, r)) * 32_767).littleEndian)
        }
        let body = samples.withUnsafeBytes { Data($0) }
        let rate = UInt32(MusicTrack.sampleRate)

        var data = Data()
        func number<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: "RIFF".utf8); number(UInt32(36 + body.count))
        data.append(contentsOf: "WAVEfmt ".utf8); number(UInt32(16))
        number(UInt16(1)); number(UInt16(2)); number(rate); number(rate * 4); number(UInt16(4)); number(UInt16(16))
        data.append(contentsOf: "data".utf8); number(UInt32(body.count))
        data.append(body)
        return data
    }
}
