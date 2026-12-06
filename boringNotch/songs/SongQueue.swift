//
//  SongQueue.swift
//  Lets Next and Previous walk through the YouTube Music results shown in the Songs tab.
//
//  A song started from a link has only YouTube's own radio after it, so the notch's Next would
//  jump to some unrelated song. Instead, when the playing song is one that was picked from a
//  list, Next and Previous move to its neighbours in that list.
//

import Foundation

@MainActor
enum SongQueue {
    private static var songs: [SongResult] = []
    private static var currentID: String?

    /// Remembers the list a song was picked from.
    static func set(_ list: [SongResult], startedWith song: SongResult) {
        songs = list
        currentID = song.id
    }

    /// Moves to the next (`offset` 1) or previous (-1) song of the list.
    /// Returns false when the playing song isn't from the list, so the normal command should run.
    static func step(_ offset: Int, playingTitle: String) async -> Bool {
        guard let index = songs.firstIndex(where: { $0.id == currentID }),
              matches(songs[index].title, playingTitle) else { return false }

        // Like a real Previous button: past the first few seconds it restarts the song.
        let music = MusicManager.shared
        if offset < 0, music.estimatedPlaybackPosition() > 3 {
            music.seek(to: 0)
            return true
        }

        let target = index + offset
        guard songs.indices.contains(target) else { return true }   // end of the list: stay put
        currentID = songs[target].id
        _ = await YouTubeMusicLauncher.play(songs[target])
        return true
    }

    /// The playing title can differ a little from the search result's ("Song" vs "Song (Remastered)").
    private static func matches(_ a: String, _ b: String) -> Bool {
        let x = a.lowercased(), y = b.lowercased()
        return !x.isEmpty && !y.isEmpty && (x.contains(y) || y.contains(x))
    }
}
