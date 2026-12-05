//
//  AmbientSynth.swift
//  Generates the synthesised background sounds (noise, ocean, wind, fire...) one stereo frame at a time.
//
//  Everything here is original code with no recorded material. Each sound is shaped noise or tones,
//  slowly varied so it doesn't sound like a short loop. The noise approach (brown, pink, white) is
//  adapted from the MIT-licensed Oak project.
//

import Foundation

/// Renders sound on the audio thread. Each instance is owned by exactly one render callback.
final class NoiseSource: @unchecked Sendable {
    private let sampleRate: Float
    private var state: UInt64 = UInt64.random(in: 1...UInt64.max)

    // Filter memory
    private var brownLast: Float = 0
    private var b0: Float = 0, b1: Float = 0, b2: Float = 0     // Paul Kellet's economy pink filter
    private var lp1: Float = 0, lp2: Float = 0, lp3: Float = 0

    // Slow movement (phases run 0..<1)
    private var phA: Float = 0, phB: Float = 0, phC: Float = 0

    // Fireplace
    private var crackle: Float = 0, pop: Float = 0

    // Night crickets and tones
    private var cricketPhase: [Float] = [0, 0, 0]
    private var chirpClock: [Float] = [0, 0.4, 0.7]
    private var tonePhase: (Float, Float) = (0, 0)

    init(sampleRate: Double) {
        self.sampleRate = Float(sampleRate)
    }

    // MARK: Building blocks

    private func white() -> Float {
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        let unit = Float((state &* 2685821657736338717) >> 40) / Float(0x00FF_FFFF)
        return unit * 2 - 1
    }

    private func chance(perSecond rate: Float) -> Bool {
        (white() * 0.5 + 0.5) < rate / sampleRate
    }

    /// One-pole low-pass coefficient for a cutoff in Hz.
    private func coefficient(_ hz: Float) -> Float {
        min(1, 2 * .pi * hz / sampleRate)
    }

    private func advance(_ phase: inout Float, period seconds: Float) {
        phase += 1 / (seconds * sampleRate)
        if phase >= 1 { phase -= 1 }
    }

    private func wave(_ phase: Float, offset: Float = 0) -> Float {
        sin(2 * .pi * (phase + offset))
    }

    private func pinkSample() -> Float {
        let w = white()
        b0 = 0.99765 * b0 + w * 0.0990460
        b1 = 0.96300 * b1 + w * 0.2965164
        b2 = 0.57000 * b2 + w * 1.0526913
        return (b0 + b1 + b2 + w * 0.1848) * 0.08
    }

    private func soft(_ x: Float) -> Float { tanh(x) }

    // MARK: Sounds

    /// One stereo frame (left, right).
    func next(_ sound: AmbientSound) -> (Float, Float) {
        switch sound {
        case .off, .rain, .forest:
            return (0, 0)   // silent here; rain and forest are played from recordings
        case .white:
            let v = white() * 0.18
            return (v, v)
        case .brown:
            brownLast = (brownLast + 0.02 * white()) / 1.02
            let v = max(-1, min(1, brownLast * 3.5)) * 0.5
            return (v, v)
        case .pink:
            let v = pinkSample()
            return (v, v)
        case .ocean:
            return mono(ocean())
        case .wind:
            return mono(wind())
        case .stream:
            return mono(stream())
        case .fireplace:
            return mono(fireplace())
        case .fan:
            return mono(fan())
        case .night:
            return night()
        case .alpha:
            return alpha()
        }
    }

    private func mono(_ v: Float) -> (Float, Float) { (v, v) }

    /// Waves that swell and fall back, brighter as they crash.
    private func ocean() -> Float {
        advance(&phA, period: 8.3)
        advance(&phB, period: 12.7)
        let swell = 0.5 + 0.5 * wave(phA)
        let drift = 0.6 + 0.4 * (0.5 + 0.5 * wave(phB, offset: 0.2))
        let level = 0.2 + 0.8 * swell * swell * drift
        let a = coefficient(220 + 1900 * level)
        lp1 += a * (white() - lp1)
        lp2 += a * (lp1 - lp2)
        return soft(lp2 * level * 3.2) * 0.42
    }

    /// Air moving past: a band of noise that rises and falls in gusts.
    private func wind() -> Float {
        advance(&phA, period: 9.1)
        advance(&phB, period: 4.3)
        advance(&phC, period: 23.0)
        let gust = (0.5 + 0.5 * wave(phA)) * (0.65 + 0.35 * wave(phB, offset: 0.4)) * (0.7 + 0.3 * wave(phC))
        let a = coefficient(280 + 900 * gust)
        lp1 += a * (white() - lp1)
        lp2 += a * (lp1 - lp2)
        return soft(lp2 * (0.5 + 3.5 * gust) * 1.6) * 0.38
    }

    /// Water over stones: a bright band of noise that bubbles.
    private func stream() -> Float {
        advance(&phA, period: 0.19)
        advance(&phB, period: 0.127)
        advance(&phC, period: 0.083)
        let bubble = 0.55 + 0.45 * (wave(phA) + wave(phB, offset: 0.3) + wave(phC, offset: 0.7)) / 3
        let w = white()
        lp1 += coefficient(5200) * (w - lp1)
        lp2 += coefficient(900) * (w - lp2)
        return soft((lp1 - lp2) * bubble * 1.5) * 0.4
    }

    /// A low rumble with random crackles and pops.
    private func fireplace() -> Float {
        brownLast = (brownLast + 0.02 * white()) / 1.02
        let rumble = brownLast * 1.4
        lp1 += coefficient(2500) * (white() - lp1)
        let hiss = lp1 * 0.05
        if chance(perSecond: 22) { crackle = 0.25 + 0.75 * (white() * 0.5 + 0.5) }
        if chance(perSecond: 2.5) { pop = 0.6 + 0.4 * (white() * 0.5 + 0.5) }
        crackle *= 1 - 1 / (0.004 * sampleRate)
        pop *= 1 - 1 / (0.012 * sampleRate)
        lp2 += coefficient(4500) * (white() - lp2)
        let click = white() * crackle * 0.45 + lp2 * pop * 0.8
        return soft(rumble + hiss + click) * 0.7
    }

    /// A steady hum of moving air.
    private func fan() -> Float {
        lp1 += coefficient(1600) * (pinkSample() - lp1)
        advance(&phA, period: 0.01)    // 100 Hz
        advance(&phB, period: 0.005)   // 200 Hz
        let hum = wave(phA) * 0.02 + wave(phB) * 0.008
        return soft(lp1 * 3.2 + hum) * 0.35
    }

    /// Crickets chirping at different pitches and speeds over quiet night air.
    private func night() -> (Float, Float) {
        lp1 += coefficient(500) * (white() - lp1)
        let bed = lp1 * 0.03
        let pitch: [Float] = [4300, 4800, 3900]
        let period: [Float] = [1.1, 1.37, 1.9]
        let pan: [Float] = [0.25, 0.75, 0.5]
        var left = bed, right = bed
        for i in 0..<3 {
            chirpClock[i] += 1 / (period[i] * sampleRate)
            if chirpClock[i] >= 1 { chirpClock[i] -= 1 }
            // Each chirp is three quick pulses at the start of the cycle.
            let c = chirpClock[i] / 0.14
            var gate: Float = 0
            if c < 1 {
                let pulse = c * 3
                let f = pulse - floor(pulse)
                gate = f < 0.65 ? sin(.pi * f / 0.65) : 0
            }
            cricketPhase[i] += pitch[i] / sampleRate
            if cricketPhase[i] >= 1 { cricketPhase[i] -= 1 }
            let tone = wave(cricketPhase[i]) * gate * 0.05
            left += tone * (1 - pan[i])
            right += tone * pan[i]
        }
        return (soft(left * 22) * 0.3, soft(right * 22) * 0.3)
    }

    /// Two close tones, one per ear, 10 Hz apart (the "alpha" band), over a soft bed of noise.
    /// The effect needs headphones.
    private func alpha() -> (Float, Float) {
        tonePhase.0 += 200 / sampleRate
        tonePhase.1 += 210 / sampleRate
        if tonePhase.0 >= 1 { tonePhase.0 -= 1 }
        if tonePhase.1 >= 1 { tonePhase.1 -= 1 }
        lp1 += coefficient(900) * (pinkSample() - lp1)
        let bed = lp1 * 0.8
        return (wave(tonePhase.0) * 0.06 + bed, wave(tonePhase.1) * 0.06 + bed)
    }
}
