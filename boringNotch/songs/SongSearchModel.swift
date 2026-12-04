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
            if await !YouTubeMusicLauncher.play(song) {
                self?.startedID = nil
                self?.notice = "Couldn't open YouTube Music"
            }
        }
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
        searchTask = Task { [weak self] in
            do {
                let songs = try await SongSearchClient.shared.search(text)
                guard !Task.isCancelled else { return }
                self?.results = songs
                self?.errorMessage = songs.isEmpty ? "No songs found" : nil
            } catch {
                guard !Task.isCancelled else { return }
                self?.results = []
                self?.errorMessage = "Couldn't reach YouTube Music"
            }
            self?.isLoading = false
        }
    }
}
