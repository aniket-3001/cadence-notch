//
//  SongModels.swift
//  A song found by searching YouTube Music.
//

import Foundation

struct SongResult: Identifiable, Hashable {
    /// YouTube's video id for the track; it is all that is needed to open it in YouTube Music.
    let id: String
    let title: String
    let artist: String
    let album: String?
    let duration: String?

    /// "Album · 4:29" under the artist name.
    var detail: String {
        [album, duration].compactMap { $0 }.joined(separator: " · ")
    }

    /// The page that starts this song, then carries on with similar songs, in YouTube Music.
    var watchURL: URL {
        URL(string: "https://music.youtube.com/watch?v=\(id)")!
    }
}
