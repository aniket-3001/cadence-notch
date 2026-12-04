//
//  YouTubeMusicLauncher.swift
//  Starts a song in the YouTube Music app (the Chrome app) or, failing that, your browser.
//
//  Cadence is sandboxed, and macOS won't let a sandboxed app hand a web link to an app that
//  doesn't declare web links (which the YouTube Music app doesn't). So the link is opened
//  by Cadence's helper, which runs outside the sandbox and only opens YouTube Music songs.
//  Opening it in the same app each time reuses one window, so two songs never play at once.
//

import AppKit

enum YouTubeMusicLauncher {
    /// The bundle id Chrome gives the "YouTube Music" app when you install it from music.youtube.com.
    static let chromeAppBundleID = "com.google.Chrome.app.cinhimbnkkaeohfgghhklpknlkffjgod"

    /// Starts the song, then YouTube Music carries on with similar songs. Returns false if it couldn't be opened.
    @MainActor
    static func play(_ song: SongResult) async -> Bool {
        // Radio and a song would play over each other.
        RadioPlayer.shared.stop()
        // Music would play over it.
        let music = MusicManager.shared
        if music.isPlaying, music.bundleIdentifier == "com.apple.Music" { music.pause() }

        guard NSWorkspace.shared.urlForApplication(withBundleIdentifier: chromeAppBundleID) != nil else {
            // No YouTube Music app installed: use the browser (each song then opens a new tab).
            return NSWorkspace.shared.open(song.watchURL)
        }
        // The YouTube Music app brings itself to the front when it gets a link; the helper puts you back.
        let current = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let restore = current == Bundle.main.bundleIdentifier ? "" : (current ?? "")
        return await XPCHelperClient.shared.openYouTubeMusicSong(videoID: song.id, appBundleID: chromeAppBundleID, restoreFocusTo: restore)
    }
}
