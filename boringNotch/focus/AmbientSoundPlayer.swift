//
//  AmbientSoundPlayer.swift
//  Generates simple looping background sounds for focus sessions.
//
//  Sounds are synthesised in real time (no audio files), so there is nothing
//  to license. Recorded sounds can be added later as separate, CC0 assets.
//  The noise-generation approach is adapted from the MIT-licensed Oak project.
//

import AVFoundation
import Foundation

enum AmbientSound: String, CaseIterable, Identifiable {
    case off = "Off"
    case brown = "Brown noise"
    case pink = "Pink noise"
    case white = "White noise"
    case rain = "Rain"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .off: "speaker.slash"
        case .brown: "waveform"
        case .pink: "waveform.path"
        case .white: "dot.radiowaves.left.and.right"
        case .rain: "cloud.rain"
        }
    }
}

/// Renders noise on the audio thread. Each instance is owned by exactly one render callback.
private final class NoiseSource: @unchecked Sendable {
    private var state: UInt64 = UInt64.random(in: 1...UInt64.max)
    private var brownLast: Float = 0
    // Paul Kellet's economy pink-noise filter state
    private var b0: Float = 0, b1: Float = 0, b2: Float = 0
    // Slow random "intensity" wander for rain
    private var rainLevel: Float = 0.6
    private var rainLowpass: Float = 0
    private var rainTick: Int = 0

    private func white() -> Float {
        state ^= state >> 12
        state ^= state << 25
        state ^= state >> 27
        let unit = Float((state &* 2685821657736338717) >> 40) / Float(0x00FF_FFFF)
        return unit * 2 - 1
    }

    func next(_ sound: AmbientSound) -> Float {
        switch sound {
        case .off:
            return 0
        case .white:
            return white() * 0.18
        case .brown:
            brownLast = (brownLast + 0.02 * white()) / 1.02
            return max(-1, min(1, brownLast * 3.5)) * 0.5
        case .pink:
            let w = white()
            b0 = 0.99765 * b0 + w * 0.0990460
            b1 = 0.96300 * b1 + w * 0.2965164
            b2 = 0.57000 * b2 + w * 1.0526913
            return (b0 + b1 + b2 + w * 0.1848) * 0.08
        case .rain:
            rainTick &+= 1
            if rainTick % 24_000 == 0 {                  // drift intensity every ~0.5s
                rainLevel = 0.45 + (white() * 0.5 + 0.5) * 0.4
            }
            let w = white()
            rainLowpass += 0.35 * (w - rainLowpass)      // soften the hiss
            let drop = (white() > 0.9985) ? white() * 0.5 : 0   // occasional droplet
            return (rainLowpass * rainLevel * 0.45) + drop * 0.15
        }
    }
}

@MainActor
final class AmbientSoundPlayer {
    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private(set) var current: AmbientSound = .off

    var volume: Float = 0.5 {
        didSet { engine.mainMixerNode.outputVolume = volume }
    }

    func play(_ sound: AmbientSound) {
        stop()
        guard sound != .off else { return }

        let source = NoiseSource()
        let node = AVAudioSourceNode { _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for frame in 0..<Int(frameCount) {
                let sample = source.next(sound)
                for buffer in buffers {
                    let ptr = buffer.mData?.assumingMemoryBound(to: Float.self)
                    ptr?[frame] = sample
                }
            }
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: nil)
        engine.mainMixerNode.outputVolume = volume
        sourceNode = node

        do {
            engine.prepare()
            try engine.start()
            current = sound
        } catch {
            stop()
        }
    }

    func pause() {
        engine.pause()
    }

    func resume() {
        guard sourceNode != nil, !engine.isRunning else { return }
        try? engine.start()
    }

    func stop() {
        if let node = sourceNode {
            engine.detach(node)
            sourceNode = nil
        }
        engine.stop()
        current = .off
    }
}
