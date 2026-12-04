//
//  RadioPlayer.swift
//  Plays internet radio streams inside Cadence, with no other music app needed.
//

import AVFoundation
import Combine
import Foundation

@MainActor
final class RadioPlayer: NSObject, ObservableObject {
    static let shared = RadioPlayer()

    enum State: Equatable {
        case stopped
        case loading
        case playing
        case failed(String)
    }

    @Published private(set) var station: RadioStation?
    @Published private(set) var state: State = .stopped
    /// What the station says is playing right now ("Artist - Title"), when it sends it.
    @Published private(set) var nowPlaying: String?
    @Published private(set) var favorites: [RadioStation] = []
    @Published var volume: Double {
        didSet {
            defaults.set(volume, forKey: Keys.volume)
            player.volume = Float(volume)
        }
    }

    /// Called just before a station starts, so other music can be paused.
    var willStartPlaying: (() -> Void)?

    /// When a station was last started by the user; used to decide what the timer's Music toggle controls.
    private(set) var lastStartedAt: Date = .distantPast

    var isPlaying: Bool { state == .playing || state == .loading }
    /// True once the user has picked a station; the timer's Music toggle then controls radio.
    var hasSelection: Bool { station != nil }

    private enum Keys {
        static let favorites = "radio.favorites"
        static let last = "radio.lastStation"
        static let volume = "radio.volume"
    }

    private let defaults = UserDefaults.standard
    private let player = AVPlayer()
    private var itemObservers: [AnyCancellable] = []
    private var metadataOutput: AVPlayerItemMetadataOutput?
    private var titleTask: Task<Void, Never>?

    override init() {
        volume = defaults.object(forKey: Keys.volume) as? Double ?? 0.7
        super.init()
        player.volume = Float(volume)
        player.automaticallyWaitsToMinimizeStalling = true
        if let data = defaults.data(forKey: Keys.favorites),
           let saved = try? JSONDecoder().decode([RadioStation].self, from: data) {
            favorites = saved
        }
        if let data = defaults.data(forKey: Keys.last),
           let last = try? JSONDecoder().decode(RadioStation.self, from: data) {
            station = last          // remembered, but not started
        }
    }

    // MARK: Playback

    func play(_ station: RadioStation) {
        willStartPlaying?()
        lastStartedAt = Date()
        self.station = station
        nowPlaying = nil
        state = .loading
        if let data = try? JSONEncoder().encode(station) { defaults.set(data, forKey: Keys.last) }

        let item = AVPlayerItem(url: station.streamURL)
        let output = AVPlayerItemMetadataOutput(identifiers: nil)
        output.setDelegate(self, queue: .main)
        item.add(output)
        metadataOutput = output

        itemObservers = [
            item.publisher(for: \.status).receive(on: DispatchQueue.main).sink { [weak self] status in
                guard let self else { return }
                if status == .failed {
                    self.state = .failed("Couldn't play this station")
                }
            },
            player.publisher(for: \.timeControlStatus).receive(on: DispatchQueue.main).sink { [weak self] status in
                guard let self, self.station != nil else { return }
                switch status {
                case .playing: self.state = .playing
                case .waitingToPlayAtSpecifiedRate:
                    if case .failed = self.state {} else if self.state != .stopped { self.state = .loading }
                case .paused: break
                @unknown default: break
                }
            },
        ]
        player.replaceCurrentItem(with: item)
        player.play()
        Task { await RadioBrowserClient.shared.reportClick(stationID: station.id) }
        startTitlePolling(for: station)
    }

    /// Resume the remembered station, or stop if it is playing.
    func toggle() {
        if isPlaying { stop() } else if let station { play(station) }
    }

    func play() {                       // used by the timer's Music toggle
        if !isPlaying, let station { play(station) }
    }

    func pause() { stop() }             // a live stream can't be paused, only stopped

    func stop() {
        titleTask?.cancel()
        titleTask = nil
        player.pause()
        player.replaceCurrentItem(with: nil)
        itemObservers = []
        nowPlaying = nil
        state = .stopped
    }

    /// Streams don't hand AVPlayer their track titles, so ask for them every so often.
    private func startTitlePolling(for station: RadioStation) {
        titleTask?.cancel()
        guard !station.isHLS else { return }
        let url = station.streamURL
        titleTask = Task { [weak self] in
            while !Task.isCancelled {
                if let title = await IcyTitleReader.currentTitle(for: url), !Task.isCancelled {
                    await MainActor.run { if self?.station?.streamURL == url { self?.nowPlaying = title } }
                }
                try? await Task.sleep(nanoseconds: 20_000_000_000)
            }
        }
    }

    // MARK: Favorites

    func isFavorite(_ station: RadioStation) -> Bool {
        favorites.contains { $0.id == station.id }
    }

    func toggleFavorite(_ station: RadioStation) {
        if let index = favorites.firstIndex(where: { $0.id == station.id }) {
            favorites.remove(at: index)
        } else {
            favorites.insert(station, at: 0)
        }
        if let data = try? JSONEncoder().encode(favorites) { defaults.set(data, forKey: Keys.favorites) }
    }
}

// MARK: - Live track titles (ICY metadata)

extension RadioPlayer: AVPlayerItemMetadataOutputPushDelegate {
    nonisolated func metadataOutput(_ output: AVPlayerItemMetadataOutput,
                                    didOutputTimedMetadataGroups groups: [AVTimedMetadataGroup],
                                    from track: AVPlayerItemTrack?) {
        let title = groups.flatMap(\.items).compactMap { item -> String? in
            guard item.identifier == .icyMetadataStreamTitle || item.commonKey == .commonKeyTitle else { return nil }
            return item.stringValue
        }.first
        guard let title, !title.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        Task { @MainActor in self.nowPlaying = title }
    }
}
