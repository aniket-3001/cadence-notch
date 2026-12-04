//
//  YouTubeMusicLauncher.swift
//  Starts a song in the YouTube Music app (the Chrome app) or, failing that, your browser.
//

import AppKit

enum YouTubeMusicLauncher {
    /// The bundle id Chrome gives the "YouTube Music" app when you install it from music.youtube.com.
    static let chromeAppBundleID = "com.google.Chrome.app.cinhimbnkkaeohfgghhklpknlkffjgod"

    /// Opens the song, which starts playing, then carries on with similar songs.
    @MainActor
    static func play(_ song: SongResult) {
        // Radio and a song would play over each other.
        RadioPlayer.shared.stop()

        let url = song.watchURL
        guard let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: chromeAppBundleID) else {
            NSWorkspace.shared.open(url)
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false      // keep the keyboard and focus where they were
        NSWorkspace.shared.open([url], withApplicationAt: appURL, configuration: configuration) { _, error in
            if error != nil { DispatchQueue.main.async { _ = NSWorkspace.shared.open(url) } }
        }
    }
}
