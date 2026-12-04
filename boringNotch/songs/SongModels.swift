//
//  SongModels.swift
//  A song found by searching YouTube Music or your Apple Music library.
//

import Foundation

/// Where the Songs tab searches, and which app plays what it finds.
enum SongSource: String, CaseIterable, Identifiable {
    case youTubeMusic
    case youTubeLibrary
    case appleMusicLibrary

    var id: String { rawValue }

    var label: String {
        switch self {
        case .youTubeMusic: "YouTube Music"
        case .youTubeLibrary: "My Library"
        case .appleMusicLibrary: "Apple Music"
        }
    }

    var placeholder: String {
        switch self {
        case .youTubeMusic: "Search YouTube Music"
        case .youTubeLibrary: "Filter your YouTube Music library"
        case .appleMusicLibrary: "Search your Music library"
        }
    }
}

struct SongResult: Identifiable, Hashable {
    /// YouTube's video id for the track (all that is needed to open it in YouTube Music),
    /// or the song's persistent id in the Music library.
    let id: String
    let title: String
    let artist: String
    let album: String?
    let duration: String?
    var source: SongSource = .youTubeMusic

    /// "Album · 4:29" under the artist name.
    var detail: String {
        [album, duration].compactMap { $0 }.joined(separator: " · ")
    }

    /// The page that starts this song, then carries on with similar songs, in YouTube Music.
    var watchURL: URL {
        URL(string: "https://music.youtube.com/watch?v=\(id)")!
    }
}

/// Which part of your YouTube Music library the "My Library" source shows.
enum LibrarySection: String, CaseIterable, Identifiable {
    case liked
    case saved
    case playlists

    var id: String { rawValue }

    var label: String {
        switch self {
        case .liked: "Liked"
        case .saved: "Saved"
        case .playlists: "Playlists"
        }
    }
}

/// A playlist in your YouTube Music library.
struct LibraryPlaylist: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
}
