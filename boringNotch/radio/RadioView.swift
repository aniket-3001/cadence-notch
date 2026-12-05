//
//  RadioView.swift
//  The "Radio" tab: play internet radio with no other music app, and search for stations.
//

import SwiftUI

struct RadioView: View {
    @ObservedObject private var player = RadioPlayer.shared
    @StateObject private var search: RadioSearchModel
    @EnvironmentObject private var vm: BoringViewModel
    @State private var focusSearch = 0

    @MainActor
    init(search: RadioSearchModel? = nil) {
        _search = StateObject(wrappedValue: search ?? RadioSearchModel())
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            nowPlayingPanel
                .frame(width: 190)
            browser
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 4)
        .onAppear { search.loadInitial() }
        .onChange(of: player.favorites) { _, _ in search.refreshFavoritesIfShowing() }
    }

    // MARK: Left: what's playing

    private var nowPlayingPanel: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(player.station?.name ?? "Pick a station")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(2)
            Text(statusLine)
                .font(.caption)
                .foregroundStyle(statusColor)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Button(action: player.toggle) {
                    Image(systemName: player.isPlaying ? "stop.fill" : "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.orange))
                        .foregroundStyle(.black)
                }
                .buttonStyle(PressableButtonStyle(scale: 0.92))
                .pointerCursor()
                .disabled(player.station == nil)
                .help(player.isPlaying ? "Stop" : "Play")

                if let station = player.station {
                    Button { player.toggleFavorite(station) } label: {
                        Image(systemName: player.isFavorite(station) ? "star.fill" : "star")
                            .font(.system(size: 14))
                            .foregroundStyle(player.isFavorite(station) ? .yellow : .white)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableButtonStyle(scale: 0.88))
                    .pointerCursor()
                    .help(player.isFavorite(station) ? "Remove from favorites" : "Save to favorites")
                }
                Image(systemName: "speaker.fill").font(.system(size: 9)).foregroundStyle(.gray)
                Slider(value: $player.volume, in: 0...1)
                    .controlSize(.mini)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var statusLine: String {
        switch player.state {
        case .stopped:
            return player.station == nil ? "Search or tap a style on the right" : "Stopped"
        case .loading:
            return "Connecting…"
        case .playing:
            return player.nowPlaying ?? "Live"
        case .failed(let message):
            return message
        }
    }

    private var statusColor: Color {
        if case .failed = player.state { return .red }
        return player.state == .playing ? .green : .gray
    }

    // MARK: Right: search and results

    private var browser: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(.gray)
                    NotchSearchField(text: $search.query, placeholder: "Search stations",
                                     onSubmit: search.submit, focusTrigger: focusSearch)
                        .frame(height: 18)
                    if !search.query.isEmpty {
                        Button { search.query = "" } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 11)).foregroundStyle(.gray)
                                .frame(width: 18, height: 18).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .pointerCursor()
                        .help("Clear")
                    }
                }
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(Color.white.opacity(0.12)))
                .contentShape(Capsule())
                .onTapGesture { focusSearch += 1 }
                .textCursor()
                .frame(width: 150)
                .onChange(of: search.query) { _, _ in search.queryChanged() }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        chip("Favorites", systemImage: "star.fill", isOn: search.source == .favorites) {
                            search.select(.favorites)
                        }
                        ForEach(RadioPreset.all) { preset in
                            chip(preset.title, isOn: search.source == .preset(preset)) {
                                search.select(.preset(preset))
                            }
                        }
                    }
                }
            }
            resultsList
        }
        .frame(maxWidth: .infinity)
    }

    private func chip(_ title: String, systemImage: String? = nil, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                if let systemImage { Image(systemName: systemImage).font(.system(size: 9)) }
                Text(title).font(.system(size: 11, weight: .medium))
            }
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(Capsule().fill(isOn ? Color.orange : Color.white.opacity(0.12)))
            .foregroundStyle(isOn ? Color.black : Color.white)
        }
        .buttonStyle(PressableButtonStyle(scale: 0.95))
        .pointerCursor()
    }

    @ViewBuilder
    private var resultsList: some View {
        if search.isLoading {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let message = search.errorMessage ?? emptyFavoritesMessage {
            Text(message).font(.caption).foregroundStyle(.gray)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 2) {
                    ForEach(search.results) { station in row(station) }
                }
            }
            // Scrolling the list must not be mistaken for the swipe-up that closes the notch.
            .onHover { vm.isHoveringScrollableList = $0 }
            .onDisappear { vm.isHoveringScrollableList = false }
        }
    }

    private var emptyFavoritesMessage: String? {
        search.source == .favorites && search.results.isEmpty ? "No favorites yet. Tap ☆ on a station to save it." : nil
    }

    private func row(_ station: RadioStation) -> some View {
        let isCurrent = player.station?.id == station.id
        return Button { player.play(station) } label: {
            HStack(spacing: 8) {
                Image(systemName: isCurrent && player.isPlaying ? "waveform" : "play.fill")
                    .font(.system(size: 10))
                    .frame(width: 14)
                    .foregroundStyle(isCurrent ? Color.orange : Color.gray)
                VStack(alignment: .leading, spacing: 0) {
                    Text(station.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Text(station.detail).font(.system(size: 9)).foregroundStyle(.gray).lineLimit(1)
                }
                Spacer(minLength: 0)
                Button { player.toggleFavorite(station) } label: {
                    Image(systemName: player.isFavorite(station) ? "star.fill" : "star")
                        .font(.system(size: 11))
                        .foregroundStyle(player.isFavorite(station) ? .yellow : .gray)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointerCursor()
                .help(player.isFavorite(station) ? "Remove from favorites" : "Save to favorites")
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 7).fill(isCurrent ? Color.white.opacity(0.12) : Color.clear))
            .foregroundStyle(.white)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .clickableRow(cornerRadius: 7)
        .help("Play \(station.name)")
    }
}
