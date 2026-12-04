//
//  RadioSearchModel.swift
//  Drives the Radio tab's search box, quick-pick buttons and results list.
//

import Combine
import Foundation

@MainActor
final class RadioSearchModel: ObservableObject {
    enum Source: Equatable {
        case favorites
        case preset(RadioPreset)
        case search(String)
    }

    @Published var query = ""
    @Published private(set) var source: Source
    @Published private(set) var results: [RadioStation] = []
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private var searchTask: Task<Void, Never>?
    private var typingTask: Task<Void, Never>?
    private let client = RadioBrowserClient.shared

    init() {
        source = RadioPlayer.shared.favorites.isEmpty ? .preset(RadioPreset.all[0]) : .favorites
    }

    /// Loads whatever the tab should show when it first appears.
    func loadInitial() {
        guard results.isEmpty, !isLoading else { return }
        select(source)
    }

    func select(_ source: Source) {
        self.source = source
        errorMessage = nil
        searchTask?.cancel()
        switch source {
        case .favorites:
            results = RadioPlayer.shared.favorites
            isLoading = false
        case .preset(let preset):
            query = ""
            run { try await self.client.search(tag: preset.tag) }
        case .search(let text):
            run { try await self.client.search(text: text) }
        }
    }

    /// Called as the user types; waits for a pause before searching.
    func queryChanged() {
        typingTask?.cancel()
        let text = query.trimmingCharacters(in: .whitespaces)
        guard text.count >= 2 else { return }
        typingTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            self?.select(.search(text))
        }
    }

    func submit() {
        typingTask?.cancel()
        let text = query.trimmingCharacters(in: .whitespaces)
        if !text.isEmpty { select(.search(text)) }
    }

    func refreshFavoritesIfShowing() {
        if source == .favorites { results = RadioPlayer.shared.favorites }
    }

    private func run(_ work: @escaping () async throws -> [RadioStation]) {
        isLoading = true
        searchTask = Task { [weak self] in
            do {
                let stations = try await work()
                guard !Task.isCancelled else { return }
                self?.results = stations
                self?.errorMessage = stations.isEmpty ? "No stations match. This finds radio stations, not songs. Try a genre or station name." : nil
            } catch {
                guard !Task.isCancelled else { return }
                self?.results = []
                self?.errorMessage = "Couldn't reach the station directory"
            }
            self?.isLoading = false
        }
    }
}
