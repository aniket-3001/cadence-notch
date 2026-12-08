//
//  PlaybackFilter.swift
//  Decides which "now playing" items from the system are worth showing in the notch.
//
//  Browsers register a media item for any page with a video, such as a 20-second product clip on a
//  shopping page. Real music and long videos have a channel or artist and run longer, so short
//  clips without one are ignored.
//

import Foundation

enum PlaybackFilter {
    /// Ordinary web browsers. Their pages only answer Next and Previous inside a playlist.
    static let plainBrowsers: Set<String> = [
        "com.apple.Safari", "com.google.Chrome", "company.thebrowser.Browser", "org.mozilla.firefox",
        "com.brave.Browser", "com.microsoft.edgemac", "com.operasoftware.Opera", "com.vivaldi.Vivaldi",
        "com.kagi.kagimacOS",
    ]

    /// Clips shorter than this, with no artist, are treated as page content and not as playback.
    static let shortClipLimit: TimeInterval = 60

    /// True for a short, artist-less video playing in a plain browser tab.
    static func isBrowserClip(bundle: String, artist: String, duration: TimeInterval) -> Bool {
        plainBrowsers.contains(bundle)
            && artist.trimmingCharacters(in: .whitespaces).isEmpty
            && duration > 0
            && duration < shortClipLimit
    }
}
