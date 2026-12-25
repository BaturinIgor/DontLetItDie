import AVFoundation

/// Three short sounds, made from numbers at launch, so there is nothing to download or license.
/// They follow the ring switch and never interrupt music that is already playing.
@MainActor
enum Sound {
    enum Kind: CaseIterable { case saved, death, candle }
    static var on: Bool { UserDefaults.standard.object(forKey: "sound") as? Bool ?? true }
    private static var players: [Kind: AVAudioPlayer] = [:]
    private static let rate = 22_050.0

    static func play(_ kind: Kind) {
        guard on, DemoAPI.scene == nil else { return }
        warm()
        guard let p = players[kind] else { return }
        p.currentTime = 0
        p.play()
    }

    /// Makes the sounds ahead of the first press, so the press itself never waits for them.
    static func warm() {
        guard players.isEmpty, on, DemoAPI.scene == nil else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        for k in Kind.allCases { players[k] = try? AVAudioPlayer(data: wav(samples(k))); players[k]?.prepareToPlay() }
    }

    /// One soft note: a sine that fades in within a few milliseconds and dies away, so nothing clicks.
    private static func note(_ out: inout [Double], at start: Double, hz: Double, to end: Double? = nil, length: Double, decay: Double, gain: Double) {
        let first = Int(start * rate), count = Int(length * rate)
        if out.count < first + count { out += [Double](repeating: 0, count: first + count - out.count) }
        var phase = 0.0
        for i in 0..<count {
            let t = Double(i) / rate, f = hz + ((end ?? hz) - hz) * t / length
            phase += 2 * .pi * f / rate
            let fade = min(1, t / 0.006) * exp(-t * decay) * min(1, (length - t) / 0.02)
            out[first + i] += sin(phase) * fade * gain
        }
    }

    private static func samples(_ kind: Kind) -> [Double] {
        var s: [Double] = []
        switch kind {
        case .saved:
            // A heartbeat picking up again, then a small bright note: the battery took the charge.
            note(&s, at: 0, hz: 96, to: 52, length: 0.16, decay: 22, gain: 0.9)
            note(&s, at: 0.17, hz: 82, to: 46, length: 0.2, decay: 18, gain: 0.7)
            note(&s, at: 0.42, hz: 880, length: 0.5, decay: 7, gain: 0.22)
            note(&s, at: 0.5, hz: 1318.5, length: 0.6, decay: 6, gain: 0.18)
        case .death:
            // Two slowing beeps and the line goes flat.
            note(&s, at: 0, hz: 988, length: 0.11, decay: 2, gain: 0.2)
            note(&s, at: 0.55, hz: 988, length: 0.11, decay: 2, gain: 0.2)
            note(&s, at: 1.35, hz: 988, to: 940, length: 1.9, decay: 1.1, gain: 0.2)
        case .candle:
            note(&s, at: 0, hz: 523.25, length: 0.9, decay: 4, gain: 0.2)
            note(&s, at: 0.12, hz: 783.99, length: 1.0, decay: 4, gain: 0.16)
        }
        return s
    }

    private static func wav(_ samples: [Double]) -> Data {
        var d = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let bytes = UInt32(samples.count * 2)
        d.append(contentsOf: Array("RIFF".utf8)); put(36 + bytes); d.append(contentsOf: Array("WAVEfmt ".utf8))
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16))
        d.append(contentsOf: Array("data".utf8)); put(bytes)
        for x in samples { put(Int16(max(-1, min(1, x)) * 32_000)) }
        return d
    }
}
