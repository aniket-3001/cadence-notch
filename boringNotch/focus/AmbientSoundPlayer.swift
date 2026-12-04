//
//  AmbientSoundPlayer.swift
//  Generates simple looping background sounds for focus sessions.
//
//  Noise sounds are synthesised in real time. Rain and forest are CC0 recordings
//  (see Sounds/SOURCES.md) that are decoded once and looped without gaps.
//  The noise-generation approach is adapted from the MIT-licensed Oak project.
//

import AVFoundation
import Foundation

enum AmbientSound: String, CaseIterable, Identifiable {
    case off = "Off"
    case rain = "Rain"
    case forest = "Forest"
    case brown = "Brown noise"
    case pink = "Pink noise"
    case white = "White noise"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .off: "speaker.slash"
        case .brown: "waveform"
        case .pink: "waveform.path"
        case .white: "dot.radiowaves.left.and.right"
        case .rain: "cloud.rain"
        case .forest: "tree"
        }
    }

    /// Bundled recording for this sound, if it is a recorded (not synthesised) one.
    var recordingURL: URL? {
        switch self {
        case .rain: Bundle.main.url(forResource: "rain_loop", withExtension: "mp3")
        case .forest: Bundle.main.url(forResource: "forest_ambience", withExtension: "mp3")
        default: nil
        }
    }
}

/// Renders noise on the audio thread. Each instance is owned by exactly one render callback.
private final class NoiseSource: @unchecked Sendable {
    private var state: UInt64 = UInt64.random(in: 1...UInt64.max)
    private var brownLast: Float = 0
    // Paul Kellet's economy pink-noise filter state
    private var b0: Float = 0, b1: Float = 0, b2: Float = 0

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
        case .rain, .forest:
            return 0   // played from recordings, not synthesised
        }
    }
}

@MainActor
final class AmbientSoundPlayer {
    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioNode?
    private(set) var current: AmbientSound = .off

    var volume: Float = 0.5 {
        didSet { engine.mainMixerNode.outputVolume = volume }
    }

    func play(_ sound: AmbientSound) {
        stop()
        guard sound != .off else { return }

        if let url = sound.recordingURL {
            playRecording(url, as: sound)
            return
        }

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

    /// Decodes the file once and schedules the buffer to loop sample-accurately.
    private func playRecording(_ url: URL, as sound: AmbientSound) {
        guard let file = try? AVAudioFile(forReading: url),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                            frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil else { return }

        Self.normalize(buffer, toPeak: 0.5)   // recordings differ a lot in loudness

        let node = AVAudioPlayerNode()
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: buffer.format)
        engine.mainMixerNode.outputVolume = volume
        node.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
        sourceNode = node

        do {
            engine.prepare()
            try engine.start()
            node.play()
            current = sound
        } catch {
            stop()
        }
    }

    /// Scales the buffer so its loudest sample sits at `toPeak` (0...1).
    private static func normalize(_ buffer: AVAudioPCMBuffer, toPeak target: Float) {
        guard let channels = buffer.floatChannelData else { return }
        let frames = Int(buffer.frameLength)
        var peak: Float = 0
        for c in 0..<Int(buffer.format.channelCount) {
            for i in 0..<frames { peak = max(peak, abs(channels[c][i])) }
        }
        guard peak > 0.0001 else { return }
        let gain = target / peak
        for c in 0..<Int(buffer.format.channelCount) {
            for i in 0..<frames { channels[c][i] *= gain }
        }
    }

    func pause() {
        (sourceNode as? AVAudioPlayerNode)?.pause()
        engine.pause()
    }

    func resume() {
        guard sourceNode != nil else { return }
        if !engine.isRunning { try? engine.start() }
        (sourceNode as? AVAudioPlayerNode)?.play()
    }

    func stop() {
        if let node = sourceNode {
            (node as? AVAudioPlayerNode)?.stop()
            engine.detach(node)
            sourceNode = nil
        }
        engine.stop()
        current = .off
    }
}
