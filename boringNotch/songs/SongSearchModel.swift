//
//  SongSearchModel.swift
//  Drives the Songs tab: debounced typing, the results list, and which song was last started.
//

import Combine
import Foundation

@MainActor
final class SongSearchModel: ObservableObject {
    @Published var query = ""
    @Published private(set) var results: [SongResult] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?
    /// The song last started from this tab, so its row can be highlighted.
    @Published private(set) var startedID: String?
    /// Shown when a song couldn't be started.
    @Published private(set) var notice: String?

    /// Where to search; remembered between launches.
    @Published var source: SongSource = SongSearchModel.initialSource() {
        didSet {
            guard source != oldValue else { return }
            UserDefaults.standard.set(source.rawValue, forKey: "songsSource")
            results = []
            startedID = nil
            notice = nil
            errorMessage = nil
            submit()
        }
    }

    /// What the tab should search first. Whatever is playing right now comes first, so you can
    /// add to it without switching; otherwise the source you used last.
    private static func initialSource() -> SongSource {
        let music = MusicManager.shared
        if music.isPlaying, let app = music.bundleIdentifier {
            if app == "com.apple.Music" { return .appleMusicLibrary }
            if app.hasPrefix("com.google.Chrome") { return .youTubeMusic }
        }
        return SongSource(rawValue: UserDefaults.standard.string(forKey: "songsSource") ?? "") ?? .youTubeMusic
    }

    private var searchTask: Task<Void, Never>?
    private var typingTask: Task<Void, Never>?
    private let client = SongSearchClient.shared

    /// Called as the user types; waits for a pause before searching.
    func queryChanged() {
        typingTask?.cancel()
        let text = query.trimmingCharacters(in: .whitespaces)
        guard text.count >= 2 else {
            if text.isEmpty { clear() }
            return
        }
        typingTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            self?.search(text)
        }
    }

    func submit() {
        typingTask?.cancel()
        let text = query.trimmingCharacters(in: .whitespaces)
        if !text.isEmpty { search(text) }
    }

    func play(_ song: SongResult) {
        startedID = song.id
        notice = nil
        Task { [weak self] in
            let started: Bool
            switch song.source {
            case .youTubeMusic: started = await YouTubeMusicLauncher.play(song)
            case .appleMusicLibrary: started = await Self.playInMusic(song)
            }
            if !started {
                self?.startedID = nil
                self?.notice = song.source == .youTubeMusic ? "Couldn't open YouTube Music" : "Couldn't play in Music"
            }
        }
    }

    private static func playInMusic(_ song: SongResult) async -> Bool {
        RadioPlayer.shared.stop()
        // Don't play over whatever else is going (such as YouTube Music).
        let music = MusicManager.shared
        if music.isPlaying, music.bundleIdentifier != "com.apple.Music" { music.pause() }
        return await AppleMusicLibrary.play(song)
    }

    private func clear() {
        searchTask?.cancel()
        results = []
        errorMessage = nil
        isLoading = false
    }

    private func search(_ text: String) {
        searchTask?.cancel()
        errorMessage = nil
        isLoading = true
        let source = self.source
        searchTask = Task { [weak self] in
            do {
                let songs: [SongResult]
                switch source {
                case .youTubeMusic: songs = try await SongSearchClient.shared.search(text)
                case .appleMusicLibrary: songs = try await AppleMusicLibrary.search(text)
                }
                guard !Task.isCancelled else { return }
                self?.results = songs
                self?.errorMessage = songs.isEmpty
                    ? (source == .youTubeMusic ? "No songs found" : "No songs in your Music library match")
                    : nil
            } catch {
                guard !Task.isCancelled else { return }
                self?.results = []
                switch (source, error) {
                case (.appleMusicLibrary, AppleMusicLibrary.LibraryError.notAllowed):
                    self?.errorMessage = "Allow Cadence to control Music in System Settings → Privacy & Security → Automation"
                case (.appleMusicLibrary, _):
                    self?.errorMessage = "Couldn't search your Music library"
                default:
                    self?.errorMessage = "Couldn't reach YouTube Music"
                }
            }
            self?.isLoading = false
        }
    }
}
