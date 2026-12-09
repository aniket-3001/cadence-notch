//
//  BoringNotchXPCHelperProtocol.swift
//  BoringNotchXPCHelper
//
//  Created by Alexander on 2025-11-16.
//

import Foundation

/// The protocol that this service will vend as its API. This protocol will also need to be visible to the process hosting the service.
@objc protocol BoringNotchXPCHelperProtocol {
    func isAccessibilityAuthorized(with reply: @escaping (Bool) -> Void)
    func requestAccessibilityAuthorization()
    func ensureAccessibilityAuthorization(_ promptIfNeeded: Bool, with reply: @escaping (Bool) -> Void)
    // Keyboard backlight / CoreBrightness access (performed by the helper)
    func isKeyboardBrightnessAvailable(with reply: @escaping (Bool) -> Void)
    func currentKeyboardBrightness(with reply: @escaping (NSNumber?) -> Void)
    func setKeyboardBrightness(_ value: Float, with reply: @escaping (Bool) -> Void)
    // Screen brightness access (performed by the helper)
    func isScreenBrightnessAvailable(with reply: @escaping (Bool) -> Void)
    func currentScreenBrightness(with reply: @escaping (NSNumber?) -> Void)
    func setScreenBrightness(_ value: Float, with reply: @escaping (Bool) -> Void)
    // Starts a YouTube Music song in the YouTube Music app, then puts you back on the app you were using
    // (the YouTube Music app brings itself to the front when it receives a link).
    // Only a song id is accepted; the helper builds the web address itself.
    func openYouTubeMusicSong(videoID: String, appBundleID: String, restoreFocusTo: String, with reply: @escaping (Bool) -> Void)
    // The cover of the song the YouTube Music page is playing, in its largest size, with the song's title.
    // Replies with nothing if Chrome's scripting isn't allowed. Only Google image addresses are returned.
    func youTubeMusicArtwork(with reply: @escaping (String?, String?) -> Void)
    // When a paused app holds macOS's "now playing" place while YouTube Music plays, pauses YouTube Music for a
    // moment and resumes it so macOS lists it again. Replies whether it did so.
    func reclaimNowPlayingForYouTubeMusic(with reply: @escaping (Bool) -> Void)
    // Reads a list from the user's YouTube Music library through the signed-in YouTube Music page.
    // kind: "songs", "liked", "playlists" or "playlist" (with playlistID). Replies with a JSON array of rows,
    // or nothing if that isn't possible (no YouTube Music window, or Chrome's scripting isn't allowed).
    func youTubeMusicLibrary(kind: String, playlistID: String, with reply: @escaping (String?) -> Void)
    // YouTube Music doesn't share its repeat setting with macOS. Presses the repeat button on the page (or only
    // reads it when press is false) and replies "off", "all" or "one", or nothing if the page can't be reached.
    func youTubeMusicRepeat(press: Bool, with reply: @escaping (String?) -> Void)
    // Presses the shuffle button on the YouTube Music page, which mixes up the queue once (it has no on/off
    // state). Replies whether the button was pressed.
    func youTubeMusicShuffle(with reply: @escaping (Bool) -> Void)
}

/*
 To use the service from an application or other process, use NSXPCConnection to establish a connection to the service by doing something like this:

     connectionToService = NSXPCConnection(serviceName: "io.github.aniket-3001.cadence.xpchelper")
     connectionToService.remoteObjectInterface = NSXPCInterface(with: (any BoringNotchXPCHelperProtocol).self)
     connectionToService.resume()

 Once you have a connection to the service, you can use it like this:

     if let proxy = connectionToService.remoteObjectProxy as? BoringNotchXPCHelperProtocol {
         proxy.performCalculation(firstNumber: 23, secondNumber: 19) { result in
             NSLog("Result of calculation is: \(result)")
         }
     }

 And, when you are finished with the service, clean up the connection like this:

     connectionToService.invalidate()
*/
