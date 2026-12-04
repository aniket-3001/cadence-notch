//
//  SongsView.swift
//  The "Songs" tab: search YouTube Music from the notch and start a song in the YouTube Music app.
//

import SwiftUI

struct SongsView: View {
    @StateObject private var search = SongSearchModel()
    @EnvironmentObject private var vm: BoringViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(.gray)
                    NotchSearchField(text: $search.query, placeholder: "Search songs or artists", onSubmit: search.submit)
                        .frame(height: 20)
                }
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(Color.white.opacity(0.12)))
                .onChange(of: search.query) { _, _ in search.queryChanged() }

                Text(search.notice ?? "Plays in YouTube Music")
                    .font(.system(size: 10))
                    .foregroundStyle(search.notice == nil ? Color.gray : Color.red)
                    .lineLimit(1)
                    .fixedSize()
            }
            results
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var results: some View {
        if search.isLoading {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let message = search.errorMessage {
            Text(message).font(.caption).foregroundStyle(.gray)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if search.results.isEmpty {
            Text("Type a song or artist, then tap a result to play it")
                .font(.caption).foregroundStyle(.gray)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 2) {
                    ForEach(search.results) { song in row(song) }
                }
            }
            // Scrolling the list must not be mistaken for the swipe-up that closes the notch.
            .onHover { vm.isHoveringScrollableList = $0 }
            .onDisappear { vm.isHoveringScrollableList = false }
        }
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
    }
}
