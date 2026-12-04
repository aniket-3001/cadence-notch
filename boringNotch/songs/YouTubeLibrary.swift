//
//  YouTubeLibrary.swift
//  Reads your own YouTube Music library (liked songs, saved songs, playlists).
//
//  Cadence has no YouTube sign-in. Instead its helper asks the YouTube Music page you are already
//  signed in to (in Chrome) for the list, which needs Chrome's "Allow JavaScript from Apple Events".
//  Nothing is sent anywhere except between that page and Cadence on this Mac.
//

import Foundation

enum YouTubeLibrary {
    /// Songs from "liked", "songs" (saved) or "playlist" (needs `playlistID`). Nil if the library can't be read.
    static func songs(_ kind: String, playlistID: String = "") async -> [SongResult]? {
        guard let rows = await XPCHelperClient.shared.youTubeMusicLibrary(kind: kind, playlistID: playlistID) else { return nil }
        return rows.compactMap { row -> SongResult? in
            guard row.count >= 6, row[0] == "s" else { return nil }
            return SongResult(
                id: row[1],
                title: row[2],
                artist: row[3].isEmpty ? "Unknown artist" : row[3],
                album: row[4].isEmpty || row[4] == row[2] ? nil : row[4],
                duration: row[5].isEmpty ? nil : row[5]
            )
        }
    }

    /// Your playlists, including Liked Music. Nil if the library can't be read.
    static func playlists() async -> [LibraryPlaylist]? {
        guard let rows = await XPCHelperClient.shared.youTubeMusicLibrary(kind: "playlists") else { return nil }
        return rows.compactMap { row -> LibraryPlaylist? in
            guard row.count >= 4, row[0] == "p" else { return nil }
            return LibraryPlaylist(id: row[1], title: row[2], subtitle: row[3])
        }
    }
}
