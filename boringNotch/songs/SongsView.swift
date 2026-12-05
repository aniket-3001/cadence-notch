//
//  SongsView.swift
//  The "Songs" tab: search YouTube Music, or your Apple Music library, from the notch and play a song.
//

import SwiftUI

struct SongsView: View {
    @StateObject private var search = SongSearchModel()
    @EnvironmentObject private var vm: BoringViewModel
    @State private var focusSearch = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.gray)
                    NotchSearchField(text: $search.query, placeholder: search.source.placeholder,
                                     onSubmit: search.submit, focusTrigger: focusSearch)
                        .frame(height: 20)
                    if !search.query.isEmpty {
                        Button { search.query = "" } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(.gray)
                                .frame(width: 20, height: 20).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .pointerCursor()
                        .help("Clear")
                    }
                }
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(Color.white.opacity(0.12)))
                // Clicking anywhere in the box starts typing, and the pointer shows a text cursor.
                .contentShape(Capsule())
                .onTapGesture { focusSearch += 1 }
                .textCursor()
                .onChange(of: search.query) { _, _ in search.queryChanged() }

                sourcePicker
            }
            if search.source == .youTubeLibrary { libraryBar }
            if let notice = search.notice {
                Text(notice).font(.system(size: 10)).foregroundStyle(.red).lineLimit(1)
            }
            results
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 4)
        .onAppear { search.loadInitial() }
    }

    /// Liked / Saved / Playlists, or the way back out of an open playlist.
    private var libraryBar: some View {
        HStack(spacing: 6) {
            if let playlist = search.openPlaylist {
                Button { search.closePlaylist() } label: {
                    Label("Playlists", systemImage: "chevron.left").font(.system(size: 10))
                        .padding(.vertical, 4).padding(.trailing, 6)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(.gray)
                .pointerCursor()
                Text(playlist.title).font(.system(size: 11, weight: .semibold)).lineLimit(1)
            } else {
                ForEach(LibrarySection.allCases) { section in
                    let selected = search.librarySection == section
                    Button { search.librarySection = section } label: {
                        Text(section.label)
                            .font(.system(size: 10, weight: selected ? .semibold : .regular))
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Capsule().fill(selected ? Color.white.opacity(0.22) : Color.white.opacity(0.06)))
                            .foregroundStyle(selected ? Color.white : Color.gray)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .clickableRow(cornerRadius: 12, opacity: selected ? 0 : 0.08)
                    .help(section.label)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var sourcePicker: some View {
        HStack(spacing: 2) {
            ForEach(SongSource.allCases) { source in
                let selected = search.source == source
                Button { search.source = source } label: {
                    Text(source.label)
                        .font(.system(size: 10, weight: selected ? .semibold : .regular))
                        .lineLimit(1)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Capsule().fill(selected ? Color.white.opacity(0.22) : Color.clear))
                        .foregroundStyle(selected ? Color.white : Color.gray)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .clickableRow(cornerRadius: 12, opacity: selected ? 0 : 0.08)
                .help("Search \(source.label)")
            }
        }
        .fixedSize()
    }

    @ViewBuilder
    private var results: some View {
        if search.isLoading {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let message = search.errorMessage {
            Text(message).font(.caption).foregroundStyle(.gray)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if showsPlaylists {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 2) {
                    ForEach(search.visiblePlaylists) { playlist in playlistRow(playlist) }
                }
            }
            .onHover { vm.isHoveringScrollableList = $0 }
            .onDisappear { vm.isHoveringScrollableList = false }
        } else if search.results.isEmpty {
            Text(emptyHint)
                .font(.caption).foregroundStyle(.gray)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 2) {
                    ForEach(search.visibleSongs) { song in row(song) }
                }
            }
            // Scrolling the list must not be mistaken for the swipe-up that closes the notch.
            .onHover { vm.isHoveringScrollableList = $0 }
            .onDisappear { vm.isHoveringScrollableList = false }
        }
    }

    private var showsPlaylists: Bool {
        search.source == .youTubeLibrary && search.librarySection == .playlists && search.openPlaylist == nil
            && !search.playlists.isEmpty
    }

    private var emptyHint: String {
        switch search.source {
        case .youTubeMusic: "Type a song or artist, then tap a result to play it"
        case .youTubeLibrary: "Pick Liked, Saved or Playlists, then tap a song"
        case .appleMusicLibrary: "Type a song or artist from your library, then tap a result"
        }
    }

    private func playlistRow(_ playlist: LibraryPlaylist) -> some View {
        Button { search.open(playlist) } label: {
            HStack(spacing: 8) {
                Image(systemName: "music.note.list").font(.system(size: 10)).frame(width: 14).foregroundStyle(.gray)
                Text(playlist.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                Spacer(minLength: 8)
                Text(playlist.subtitle).font(.system(size: 9)).foregroundStyle(.gray).lineLimit(1)
                    .frame(maxWidth: 150, alignment: .trailing)
                Image(systemName: "chevron.right").font(.system(size: 9)).foregroundStyle(.gray)
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .foregroundStyle(.white)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .clickableRow(cornerRadius: 7)
    }

    private func row(_ song: SongResult) -> some View {
        let started = search.startedID == song.id
        return Button { search.play(song) } label: {
            HStack(spacing: 8) {
                Image(systemName: started ? "waveform" : "play.fill")
                    .font(.system(size: 10))
                    .frame(width: 14)
                    .foregroundStyle(started ? Color.orange : Color.gray)
                VStack(alignment: .leading, spacing: 0) {
                    Text(song.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    Text(song.artist).font(.system(size: 10)).foregroundStyle(.gray).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(song.detail).font(.system(size: 9)).foregroundStyle(.gray).lineLimit(1)
                    .frame(maxWidth: 150, alignment: .trailing)
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 7).fill(started ? Color.white.opacity(0.12) : Color.clear))
            .foregroundStyle(.white)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .clickableRow(cornerRadius: 7)
        .help("Play \(song.title)")
    }
}
