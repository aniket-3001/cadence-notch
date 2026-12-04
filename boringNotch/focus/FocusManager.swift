//
//  FocusManager.swift
//  Owns the Pomodoro timer, chimes, ambient sound and daily stats.
//
//  Timer/cycle design adapted from the MIT-licensed Oak project (jellydn/oak).
//

import AppKit
import Combine
import Foundation

/// The slice of the music player the timer needs. MusicManager provides it (see FocusMusicBridge.swift).
@MainActor
protocol FocusMusicControlling: AnyObject {
    var isPlaying: Bool { get }
    func play()
    func pause()
}

@MainActor
final class FocusManager: ObservableObject {
    static let shared = FocusManager(music: FocusManager.defaultMusic())

    // MARK: Published state
    @Published private(set) var runState: FocusRunState = .idle
    @Published private(set) var phase: FocusPhase = .focus
    @Published private(set) var remainingSeconds: Int
    @Published private(set) var totalSeconds: Int
    @Published private(set) var completedRounds: Int = 0
    @Published private(set) var today: FocusDayStats
    /// True while the background sound is actually playing (started by hand or by the timer).
    @Published private(set) var isAmbientPlaying = false

    // MARK: Settings (persisted)
    @Published var presetID: String {
        didSet {
            defaults.set(presetID, forKey: Keys.preset)
            if runState == .idle { resetToIdle() }
        }
    }
    @Published var ambientSound: AmbientSound {
        didSet {
            defaults.set(ambientSound.rawValue, forKey: Keys.sound)
            // Picking a sound starts it right away; picking "Off" stops it.
            ambientManuallyOn = ambientSound != .off
            if ambientSound != .off { suppressTimerAmbient = false }
            applyAmbient()
        }
    }
    @Published var ambientVolume: Double {
        didSet {
            defaults.set(ambientVolume, forKey: Keys.volume)
            player.volume = Float(ambientVolume)
        }
    }
    @Published var chimesEnabled: Bool {
        didSet { defaults.set(chimesEnabled, forKey: Keys.chimes) }
    }
    /// Play music while focusing and pause it on breaks, whichever app is playing.
    @Published var musicFollowsTimer: Bool {
        didSet {
            defaults.set(musicFollowsTimer, forKey: Keys.musicLink)
            musicWasWanted = false      // forget the old state so turning this on mid-session plays right away
            syncMusic()
        }
    }
    @Published var autoStartNext: Bool {
        didSet { defaults.set(autoStartNext, forKey: Keys.autoStart) }
    }

    var preset: FocusPreset { FocusPreset.preset(withID: presetID) }

    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        return 1 - Double(remainingSeconds) / Double(totalSeconds)
    }

    // MARK: Private
    private enum Keys {
        static let preset = "focus.preset"
        static let sound = "focus.sound"
        static let volume = "focus.volume"
        static let chimes = "focus.chimes"
        static let autoStart = "focus.autoStart"
        static let musicLink = "focus.musicFollowsTimer"
        static let stats = "focus.todayStats"
    }

    private let defaults = UserDefaults.standard
    private let player = AmbientSoundPlayer()
    private var cycle = FocusCycle()
    private var timer: Timer?
    private var endDate: Date?
    private var lastCreditedAt: Date?
    /// The user pressed play on the background sound, so it plays whatever the timer is doing.
    private var ambientManuallyOn = false
    /// The user stopped a sound that the timer had started; stays off until the next phase.
    private var suppressTimerAmbient = false
    private var musicWasWanted = false
    private let music: FocusMusicControlling?

    init(music: FocusMusicControlling?) {
        self.music = music
        let presetID = defaults.string(forKey: Keys.preset) ?? FocusPreset.classic.id
        self.presetID = presetID
        self.ambientSound = AmbientSound(rawValue: defaults.string(forKey: Keys.sound) ?? "") ?? .off
        self.ambientVolume = defaults.object(forKey: Keys.volume) as? Double ?? 0.5
        self.chimesEnabled = defaults.object(forKey: Keys.chimes) as? Bool ?? true
        self.autoStartNext = defaults.object(forKey: Keys.autoStart) as? Bool ?? true
        self.musicFollowsTimer = defaults.object(forKey: Keys.musicLink) as? Bool ?? false

        let initial = FocusPreset.preset(withID: presetID).focusMinutes * 60
        self.remainingSeconds = initial
        self.totalSeconds = initial

        let key = FocusDayStats.key()
        if let data = defaults.data(forKey: Keys.stats),
           let saved = try? JSONDecoder().decode(FocusDayStats.self, from: data), saved.day == key {
            self.today = saved
        } else {
            self.today = FocusDayStats(day: key, focusSeconds: 0, sessions: 0)
        }
        player.volume = Float(ambientVolume)
    }

    // MARK: Controls

    func toggle() {
        switch runState {
        case .idle: start()
        case .running: pause()
        case .paused: resume()
        }
    }

    func start() {
        beginPhase(cycle.phase)
        resume()
    }

    func pause() {
        guard runState == .running else { return }
        creditElapsedFocus()
        if let endDate { remainingSeconds = max(0, Int(ceil(endDate.timeIntervalSinceNow))) }
        stopTimer()
        runState = .paused
        applyAmbient()
    }

    func resume() {
        guard runState != .running else { return }
        endDate = Date().addingTimeInterval(TimeInterval(remainingSeconds))
        lastCreditedAt = Date()
        runState = .running
        startTimer()
        applyAmbient()
    }

    /// Play or stop the background sound on its own, without touching the timer.
    func toggleAmbient() {
        if isAmbientPlaying {
            ambientManuallyOn = false
            suppressTimerAmbient = true
        } else if ambientSound == .off {
            ambientSound = .rain      // didSet starts it
            return
        } else {
            ambientManuallyOn = true
            suppressTimerAmbient = false
        }
        applyAmbient()
    }

    func reset() {
        stopTimer()
        creditElapsedFocus()
        cycle.reset()
        resetToIdle()
    }

    /// Jump to the next phase right away.
    func skip() {
        creditElapsedFocus()
        let wasRunning = runState == .running
        advancePhase(chime: false)
        if wasRunning { resume() }
    }

    // MARK: Internals

    private func resetToIdle() {
        stopTimer()
        runState = .idle
        phase = cycle.phase
        completedRounds = cycle.completedRounds
        totalSeconds = cycle.duration(for: preset)
        remainingSeconds = totalSeconds
        applyAmbient()
    }

    private func beginPhase(_ phase: FocusPhase) {
        self.phase = phase
        suppressTimerAmbient = false
        completedRounds = cycle.completedRounds
        totalSeconds = cycle.duration(for: preset)
        remainingSeconds = totalSeconds
    }

    private func startTimer() {
        stopTimer()
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        guard let endDate else { return }
        let left = max(0, Int(ceil(endDate.timeIntervalSinceNow)))
        if left != remainingSeconds { remainingSeconds = left }
        creditElapsedFocus()
        if left <= 0 { phaseFinished() }
    }

    private func phaseFinished() {
        stopTimer()
        creditElapsedFocus()
        if phase == .focus {
            today.sessions += 1
            saveStats()
        }
        advancePhase(chime: true)
        if autoStartNext { resume() } else { runState = .paused; applyAmbient() }
    }

    private func advancePhase(chime: Bool) {
        stopTimer()
        let finishedFocus = phase == .focus
        cycle.advance(for: preset)
        beginPhase(cycle.phase)
        if chime && chimesEnabled { playChime(finishedFocus: finishedFocus) }
        if runState == .running { runState = .paused }
    }

    private func playChime(finishedFocus: Bool) {
        // Built-in macOS sounds: nothing to license or bundle.
        NSSound(named: finishedFocus ? "Hero" : "Glass")?.play()
    }

    /// Plays music while a focus phase is running and pauses it otherwise. Only acts when that
    /// state changes, so it never fights a track the user starts or stops by hand mid-phase.
    private func syncMusic() {
        guard musicFollowsTimer, let music else { return }
        let wanted = runState == .running && phase == .focus
        guard wanted != musicWasWanted else { return }
        musicWasWanted = wanted
        if wanted {
            if !music.isPlaying { music.play() }
        } else if music.isPlaying {
            music.pause()
        }
    }

    /// Called after every timer state change: updates the background sound and the music link.
    private func applyAmbient() {
        defer { syncMusic() }
        // Plays when started by hand, or while a focus phase is running.
        let timerWantsIt = runState == .running && phase == .focus && !suppressTimerAmbient
        let shouldPlay = ambientSound != .off && (ambientManuallyOn || timerWantsIt)
        isAmbientPlaying = shouldPlay

        if shouldPlay {
            if player.current == ambientSound { player.resume() } else { player.play(ambientSound) }
        } else if ambientSound == .off {
            player.stop()
        } else {
            player.pause()
        }
    }

    // MARK: Stats

    private func creditElapsedFocus() {
        guard phase == .focus, let last = lastCreditedAt, runState == .running else {
            lastCreditedAt = runState == .running ? Date() : nil
            return
        }
        let now = Date()
        let delta = Int(now.timeIntervalSince(last))
        if delta > 0 {
            rolloverStatsIfNeeded()
            today.focusSeconds += delta
            lastCreditedAt = last.addingTimeInterval(TimeInterval(delta))
            saveStats()
        }
    }

    private func rolloverStatsIfNeeded() {
        let key = FocusDayStats.key()
        if today.day != key { today = FocusDayStats(day: key, focusSeconds: 0, sessions: 0) }
    }

    private func saveStats() {
        if let data = try? JSONEncoder().encode(today) { defaults.set(data, forKey: Keys.stats) }
    }
}
