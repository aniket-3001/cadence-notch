//
//  AmbientSoundPlayer.swift
//  Generates simple looping background sounds for focus sessions.
//
//  Most sounds are synthesised in real time (see AmbientSynth.swift). Rain and forest are CC0 recordings
//  (see Sounds/SOURCES.md) that are decoded once and looped without gaps.
//  The noise-generation approach is adapted from the MIT-licensed Oak project.
//

import AVFoundation
import Foundation

enum AmbientSound: String, CaseIterable, Identifiable {
    case off = "Off"
    case rain = "Rain"
    case forest = "Forest"
    case ocean = "Ocean"
    case stream = "Stream"
    case wind = "Wind"
    case night = "Night crickets"
    case fireplace = "Fireplace"
    case fan = "Fan"
    case brown = "Brown noise"
    case pink = "Pink noise"
    case white = "White noise"
    case alpha = "Alpha waves"

    var id: String { rawValue }

    enum Category: String, CaseIterable, Identifiable {
        case nature = "Nature"
        case cozy = "Cozy"
        case noise = "Noise & tones"
        var id: String { rawValue }
    }

    /// Where the sound sits in the picker. `off` has none.
    var category: Category? {
        switch self {
        case .off: nil
        case .rain, .forest, .ocean, .stream, .wind, .night: .nature
        case .fireplace, .fan: .cozy
        case .brown, .pink, .white: .noise
        case .alpha: .noise
        }
    }

    static func sounds(in category: Category) -> [AmbientSound] {
        allCases.filter { $0.category == category }
    }

    var icon: String {
        switch self {
        case .off: "speaker.slash"
        case .brown: "waveform"
        case .pink: "waveform.path"
        case .white: "dot.radiowaves.left.and.right"
        case .rain: "cloud.rain"
        case .forest: "tree"
        case .ocean: "water.waves"
        case .stream: "drop"
        case .wind: "wind"
        case .night: "moon.stars"
        case .fireplace: "flame"
        case .fan: "fan"
        case .alpha: "brain.head.profile"
        }
    }

    /// A short note shown as a tooltip while the sound is selected, where it needs one.
    var note: String? {
        self == .alpha ? "Alpha waves work best with headphones: each ear hears a slightly different tone." : nil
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

        let rate = engine.mainMixerNode.outputFormat(forBus: 0).sampleRate
        let source = NoiseSource(sampleRate: rate > 0 ? rate : 48_000)
        let node = AVAudioSourceNode { _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            for frame in 0..<Int(frameCount) {
                let (left, right) = source.next(sound)
                for (index, buffer) in buffers.enumerated() {
                    let ptr = buffer.mData?.assumingMemoryBound(to: Float.self)
                    ptr?[frame] = index == 1 ? right : left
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
