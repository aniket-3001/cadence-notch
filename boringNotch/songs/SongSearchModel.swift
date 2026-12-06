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
            playlists = []
            openPlaylist = nil
            startedID = nil
            notice = nil
            errorMessage = nil
            if source == .youTubeLibrary { loadLibrary() } else { submit() }
        }
    }

    // MARK: - YouTube Music library ("My Library")

    @Published var librarySection: LibrarySection = .liked {
        didSet {
            guard librarySection != oldValue else { return }
            openPlaylist = nil
            loadLibrary()
        }
    }
    @Published private(set) var playlists: [LibraryPlaylist] = []
    /// The playlist being looked at inside the Playlists section.
    @Published private(set) var openPlaylist: LibraryPlaylist?

    /// What the list shows: the loaded songs, narrowed by whatever is typed in the box.
    var visibleSongs: [SongResult] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard source == .youTubeLibrary, !text.isEmpty else { return results }
        return results.filter { [$0.title, $0.artist, $0.album ?? ""].contains { $0.localizedCaseInsensitiveContains(text) } }
    }

    var visiblePlaylists: [LibraryPlaylist] {
        let text = query.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return playlists }
        return playlists.filter { $0.title.localizedCaseInsensitiveContains(text) }
    }

    /// Loads the library when the tab opens already set to "My Library".
    func loadInitial() {
        guard source == .youTubeLibrary, results.isEmpty, playlists.isEmpty, !isLoading else { return }
        loadLibrary()
    }

    func open(_ playlist: LibraryPlaylist) {
        openPlaylist = playlist
        query = ""
        loadLibrary()
    }

    func closePlaylist() {
        openPlaylist = nil
        query = ""
        loadLibrary()
    }

    private func loadLibrary() {
        searchTask?.cancel()
        errorMessage = nil
        isLoading = true
        results = []
        playlists = []
        let section = librarySection
        let playlist = openPlaylist
        searchTask = Task { [weak self] in
            if section == .playlists, playlist == nil {
                let list = await YouTubeLibrary.playlists()
                guard !Task.isCancelled else { return }
                self?.playlists = list ?? []
                self?.errorMessage = list == nil ? Self.libraryUnavailable : (list?.isEmpty == true ? "No playlists" : nil)
            } else {
                let songs: [SongResult]?
                if let playlist {
                    songs = await YouTubeLibrary.songs("playlist", playlistID: playlist.id)
                } else {
                    songs = await YouTubeLibrary.songs(section == .liked ? "liked" : "songs")
                }
                guard !Task.isCancelled else { return }
                self?.results = songs ?? []
                self?.errorMessage = songs == nil ? Self.libraryUnavailable : (songs?.isEmpty == true ? "No songs here" : nil)
            }
            self?.isLoading = false
        }
    }

    private static let libraryUnavailable = "Couldn't read your YouTube Music library. Play any song once so the app is open, and turn on Chrome's View → Developer → Allow JavaScript from Apple Events."

    /// What the tab should search first. Whatever is playing right now comes first, so you can
    /// add to it without switching; otherwise the source you used last.
    private static func initialSource() -> SongSource {
        let saved = SongSource(rawValue: UserDefaults.standard.string(forKey: "songsSource") ?? "")
        let music = MusicManager.shared
        if music.isPlaying, let app = music.bundleIdentifier {
            if app == "com.apple.Music" { return .appleMusicLibrary }
            if app.hasPrefix("com.google.Chrome") { return saved == .youTubeLibrary ? .youTubeLibrary : .youTubeMusic }
        }
        return saved ?? .youTubeMusic
    }

    private var searchTask: Task<Void, Never>?
    private var typingTask: Task<Void, Never>?
    private let client = SongSearchClient.shared

    /// Called as the user types; waits for a pause before searching.
    func queryChanged() {
        typingTask?.cancel()
        // In "My Library" the box just narrows the loaded list.
        guard source != .youTubeLibrary else { return }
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
        guard source != .youTubeLibrary else { return }
        let text = query.trimmingCharacters(in: .whitespaces)
        if !text.isEmpty { search(text) }
    }

    func play(_ song: SongResult) {
        // Next and Previous then walk through what's listed, starting from this song.
        if song.source == .appleMusicLibrary {
            AppleMusicLibrary.queue = visibleSongs.map(\.id)
        } else {
            SongQueue.set(visibleSongs, startedWith: song)
        }
        startedID = song.id
        notice = nil
        Task { [weak self] in
            let started: Bool
            switch song.source {
            case .youTubeMusic, .youTubeLibrary: started = await YouTubeMusicLauncher.play(song)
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
                case .youTubeMusic, .youTubeLibrary: songs = try await SongSearchClient.shared.search(text)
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
