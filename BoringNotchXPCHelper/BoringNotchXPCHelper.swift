//
//  BoringNotchXPCHelper.swift
//  BoringNotchXPCHelper
//
//  Created by Alexander on 2025-11-16.
//

import AppKit
import Foundation
import ApplicationServices
import IOKit
import IOKit.pwr_mgt
import CoreGraphics

class BoringNotchXPCHelper: NSObject, BoringNotchXPCHelperProtocol {
    
    @objc func isAccessibilityAuthorized(with reply: @escaping (Bool) -> Void) {
        reply(AXIsProcessTrusted())
    }

    @objc func requestAccessibilityAuthorization() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        AXIsProcessTrustedWithOptions(options)
    }

    @objc func ensureAccessibilityAuthorization(_ promptIfNeeded: Bool, with reply: @escaping (Bool) -> Void) {
        if AXIsProcessTrusted() {
            reply(true)
            return
        }

        if promptIfNeeded {
            requestAccessibilityAuthorization()
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            reply(AXIsProcessTrusted())
        }
    }
    
    private class KeyboardBrightnessClient {
        private static let keyboardID: UInt64 = 1
        private var clientInstance: NSObject?
        private let getSelector = NSSelectorFromString("brightnessForKeyboard:")
        private let setSelector = NSSelectorFromString("setBrightness:forKeyboard:")

        init() {
            var loaded = false
            let bundlePaths = [
                "/System/Library/PrivateFrameworks/CoreBrightness.framework",
                "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness"
            ]
            for path in bundlePaths where !loaded {
                if let bundle = Bundle(path: path) {
                    loaded = bundle.load()
                }
            }
            if loaded, let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type {
                clientInstance = cls.init()
            }
        }

        var isAvailable: Bool { clientInstance != nil }

        func currentBrightness() -> Float? {
            guard let clientInstance,
                  let fn: BrightnessGetter = methodIMP(on: clientInstance, selector: getSelector, as: BrightnessGetter.self)
            else { return nil }
            return fn(clientInstance, getSelector, Self.keyboardID)
        }

        func setBrightness(_ value: Float) -> Bool {
            guard let clientInstance,
                  let fn: BrightnessSetter = methodIMP(on: clientInstance, selector: setSelector, as: BrightnessSetter.self)
            else { return false }
            return fn(clientInstance, setSelector, value, Self.keyboardID).boolValue
        }

        private typealias BrightnessGetter = @convention(c) (NSObject, Selector, UInt64) -> Float
        private typealias BrightnessSetter = @convention(c) (NSObject, Selector, Float, UInt64) -> ObjCBool

        private func methodIMP<T>(on object: NSObject, selector: Selector, as type: T.Type) -> T? {
            guard let cls = object_getClass(object),
                  let method = class_getInstanceMethod(cls, selector)
            else { return nil }
            let imp = method_getImplementation(method)
            return unsafeBitCast(imp, to: type)
        }
    }

    private static let keyboardClient = KeyboardBrightnessClient()

    @objc func isKeyboardBrightnessAvailable(with reply: @escaping (Bool) -> Void) {
        reply(Self.keyboardClient.isAvailable)
    }

    @objc func currentKeyboardBrightness(with reply: @escaping (NSNumber?) -> Void) {
        reply(Self.keyboardClient.currentBrightness().map { NSNumber(value: $0) })
    }

    @objc func setKeyboardBrightness(_ value: Float, with reply: @escaping (Bool) -> Void) {
        reply(Self.keyboardClient.setBrightness(value))
    }
    // MARK: - Screen Brightness (moved from client app into helper)

    @objc func isScreenBrightnessAvailable(with reply: @escaping (Bool) -> Void) {
        var b: Float = 0
        reply(displayServicesGetBrightness(displayID: CGMainDisplayID(), out: &b) || ioServiceFor(displayID: CGMainDisplayID()) != nil)
    }

    @objc func currentScreenBrightness(with reply: @escaping (NSNumber?) -> Void) {
        var b: Float = 0
        if displayServicesGetBrightness(displayID: CGMainDisplayID(), out: &b) {
            reply(NSNumber(value: b))
            return
        }
        if let io = ioServiceFor(displayID: CGMainDisplayID()) {
            var level: Float = 0
            if IODisplayGetFloatParameter(io, 0, kIODisplayBrightnessKey as CFString, &level) == kIOReturnSuccess {
                IOObjectRelease(io)
                reply(NSNumber(value: level))
                return
            }
            IOObjectRelease(io)
        }
        reply(nil)
    }

    /// macOS lists one app as "now playing". A paused app (such as Music) can keep that place while YouTube Music
    /// plays, so the notch shows the wrong app. Pausing YouTube Music for a third of a second and resuming makes
    /// macOS list it again. Does nothing unless the YouTube Music page is really playing. Replies whether it did.
    /// Needs Chrome's "Allow JavaScript from Apple Events".
    @objc func reclaimNowPlayingForYouTubeMusic(with reply: @escaping (Bool) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            guard !NSRunningApplication.runningApplications(withBundleIdentifier: "com.google.Chrome").isEmpty else {
                reply(false)
                return
            }
            let result = Self.runAppleScript(Self.onMusicTab("""
            return execute t javascript "(function(){var v=document.querySelector('video');if(!v||v.paused){return 'idle';}v.pause();setTimeout(function(){v.play();},300);return 'nudged';})()"
            """))
            reply(result == "nudged")
        }
    }

    /// The artwork of the song the YouTube Music page is playing, in its largest size, with the song's title
    /// so the caller can tell it is the right song. macOS only passes on a 120-pixel version of the cover.
    /// Needs Chrome's "Allow JavaScript from Apple Events"; without it this just replies with nothing.
    @objc func youTubeMusicArtwork(with reply: @escaping (String?, String?) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            guard !NSRunningApplication.runningApplications(withBundleIdentifier: "com.google.Chrome").isEmpty,
                  let json = Self.runAppleScript(Self.onMusicTab("""
                  return execute t javascript "(function(){var m=navigator.mediaSession.metadata;if(!m||!m.artwork||!m.artwork.length){return '';}var b=m.artwork[0],n=0;m.artwork.forEach(function(a){var s=parseInt(a.sizes)||0;if(s>n){n=s;b=a;}});return JSON.stringify({t:m.title,u:b.src});})()"
                  """)),
                  let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: String],
                  let title = object["t"], let link = object["u"],
                  let url = URL(string: link), url.scheme == "https", let host = url.host,
                  ["googleusercontent.com", "ggpht.com", "ytimg.com"].contains(where: { host == $0 || host.hasSuffix("." + $0) })
            else {
                reply(nil, nil)
                return
            }
            reply(title, link)
        }
    }

    /// The sandboxed app cannot hand a web link to the YouTube Music app (macOS refuses links to apps
    /// that don't declare web links, for sandboxed callers only), so this helper does it.
    /// It only ever opens `https://music.youtube.com/watch?v=<song id>`, never any other address.
    ///
    /// If the YouTube Music window is already open, Chrome's scripting points it at the new song in place.
    /// Otherwise (first song, or scripting isn't allowed) any old YouTube Music app is closed and the song
    /// is opened in a fresh one, so only one player ever exists. Either way the app takes the screen for a
    /// moment, so the helper hands it straight back to the app the user was in, then hides the app once the
    /// song is playing.
    @objc func openYouTubeMusicSong(videoID: String, appBundleID: String, restoreFocusTo: String, with reply: @escaping (Bool) -> Void) {
        let chromeAppPrefix = "com.google.Chrome.app."
        let bundleIDPattern = "^[A-Za-z0-9.-]+$"
        guard videoID.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil,
              appBundleID.hasPrefix(chromeAppPrefix),
              restoreFocusTo.isEmpty || restoreFocusTo.range(of: bundleIDPattern, options: .regularExpression) != nil,
              let chromeURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.google.Chrome") else {
            reply(false)
            return
        }
        let appID = String(appBundleID.dropFirst(chromeAppPrefix.count))
        guard appID.range(of: "^[a-p]{32}$", options: .regularExpression) != nil else {
            reply(false)
            return
        }
        let songURL = "https://music.youtube.com/watch?v=\(videoID)"
        let chromeIsRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.google.Chrome").isEmpty

        // Best case: the window is already open. Point it at the new song, with no restart.
        if chromeIsRunning, Self.openSongInExistingWindow(videoID: videoID, url: songURL) {
            reply(true)
            Self.settle(appBundleID: appBundleID, restoreFocusTo: restoreFocusTo)
            return
        }

        // Opening a song in an app that is already open makes a second window, and both would play.
        // Close the old YouTube Music app first so there is only ever one player.
        for app in NSRunningApplication.runningApplications(withBundleIdentifier: appBundleID) {
            app.terminate()
            var waited = 0.0
            while kill(app.processIdentifier, 0) == 0 && waited < 3 {
                Thread.sleep(forTimeInterval: 0.1)
                waited += 0.1
            }
            if kill(app.processIdentifier, 0) == 0 { app.forceTerminate() }
        }

        let chromeArguments = ["--app-id=\(appID)", "--app-launch-url-for-shortcuts-menu-item=\(songURL)"]
        let started: Bool
        if chromeIsRunning {
            // Running Chrome again hands the request to the Chrome that is already open, then exits.
            let process = Process()
            process.executableURL = chromeURL.appendingPathComponent("Contents/MacOS/Google Chrome")
            process.arguments = chromeArguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            started = (try? process.run()) != nil
        } else {
            // Chrome isn't open: let macOS launch it properly, so it isn't tied to this helper.
            started = Self.run(["-g", "-a", chromeURL.path, "--args"] + chromeArguments)
        }
        reply(started)
        guard started else { return }
        Self.settle(appBundleID: appBundleID, restoreFocusTo: restoreFocusTo)
    }

    // MARK: - YouTube Music window handling

    /// Points an already-open YouTube Music window at the song. False if there is no such window or Chrome's
    /// scripting isn't allowed (the caller then opens a new window).
    ///
    /// First choice is to ask the page itself to play the song, which doesn't make the app take the keyboard.
    /// That only works if the user has turned on Chrome's "Allow JavaScript from Apple Events", so otherwise
    /// the address is set instead, which does bring the app forward for a moment.
    private static func openSongInExistingWindow(videoID: String, url: String) -> Bool {
        let sent = runAppleScript(onMusicTab("""
        return execute t javascript "(function(){var a=document.querySelector('ytmusic-app');if(!a){return 'none';}a.dispatchEvent(new CustomEvent('yt-navigate',{bubbles:true,composed:true,detail:{endpoint:{watchEndpoint:{videoId:'\(videoID)'}}}}));return 'sent';})()"
        """)) == "sent"
        if sent {
            // Make sure the page really moved to the song before trusting it.
            for _ in 0..<15 {
                Thread.sleep(forTimeInterval: 0.1)
                if runAppleScript(onMusicTab("return URL of t"))?.contains(videoID) == true { return true }
            }
        }
        return runAppleScript(onMusicTab("""
        set URL of t to "\(url)"
                    return "ok"
        """)) == "ok"
    }

    /// AppleScript that runs `action` on the active tab (`t`) of the first Chrome window showing YouTube Music.
    private static func onMusicTab(_ action: String) -> String {
        """
        tell application "Google Chrome"
            repeat with w in windows
                set t to active tab of w
                if (URL of t) starts with "https://music.youtube.com/" then
                    \(action)
                end if
            end repeat
            return "none"
        end tell
        """
    }

    /// Runs a script with a short time limit, so a permission prompt left unanswered can't stall playback.
    private static func runAppleScript(_ body: String) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", "with timeout of 8 seconds\n\(body)\nend timeout"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// After a song is handed to the YouTube Music app:
    /// 1. For the first moments, whenever the app grabs the keyboard, hand it straight back to the app the
    ///    user was in (it is in front for well under a second). The song still starts.
    /// 2. Once the song is really playing, hide the app so its window isn't left on screen, and make sure
    ///    the user's app still has the keyboard.
    private static func settle(appBundleID: String, restoreFocusTo: String) {
        // Without this, macOS may stop this helper as idle before it has finished.
        ProcessInfo.processInfo.disableSuddenTermination()
        DispatchQueue.global().async {
            defer { ProcessInfo.processInfo.enableSuddenTermination() }
            let startedAt = Date()
            var hidden = false
            while Date().timeIntervalSince(startedAt) < 25 {
                Thread.sleep(forTimeInterval: 0.03)
                let elapsed = Date().timeIntervalSince(startedAt)
                let front = frontmostBundleID()
                if front == appBundleID, !restoreFocusTo.isEmpty {
                    _ = run(["-b", restoreFocusTo])
                }
                // Under about 3 seconds, audio is more likely the old song or something else in Chrome.
                if !hidden, elapsed >= 3, chromeIsPlayingAudio() {
                    NSRunningApplication.runningApplications(withBundleIdentifier: appBundleID).forEach { $0.hide() }
                    hidden = true
                    // Hiding the front app hands the keyboard to some other app; keep watching for a moment.
                    let hiddenAt = Date()
                    while Date().timeIntervalSince(hiddenAt) < 1.5 {
                        Thread.sleep(forTimeInterval: 0.1)
                        if !restoreFocusTo.isEmpty, frontmostBundleID() != restoreFocusTo { _ = run(["-b", restoreFocusTo]) }
                    }
                    return
                }
            }
        }
    }

    /// True while Chrome (which hosts the YouTube Music app) is playing sound.
    private static func chromeIsPlayingAudio() -> Bool {
        var raw: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&raw) == kIOReturnSuccess,
              let all = raw?.takeRetainedValue() as? [AnyHashable: Any] else { return false }
        for (key, value) in all {
            guard let pid = (key as? NSNumber)?.int32Value,
                  NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == "com.google.Chrome",
                  let assertions = value as? [[String: Any]] else { continue }
            if assertions.contains(where: { ($0["AssertName"] as? String) == "Playing audio" }) { return true }
        }
        return false
    }

    /// The app that has the keyboard right now. (NSWorkspace's answer goes stale in a background service, so
    /// this asks macOS directly with `lsappinfo`.)
    private static func frontmostBundleID() -> String {
        func capture(_ arguments: [String]) -> String? {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/lsappinfo")
            process.arguments = arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return String(data: data, encoding: .utf8)
        }
        guard let asn = capture(["front"])?.trimmingCharacters(in: .whitespacesAndNewlines), !asn.isEmpty,
              let info = capture(["info", "-only", "bundleid", asn]),
              let start = info.range(of: "bundleID=\"") else { return "" }
        let rest = info[start.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return "" }
        return String(rest[..<end])
    }

    private static func run(_ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = arguments
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    @objc func setScreenBrightness(_ value: Float, with reply: @escaping (Bool) -> Void) {
        let clamped = max(0, min(1, value))
        if displayServicesSetBrightness(displayID: CGMainDisplayID(), value: clamped) {
            reply(true)
            return
        }
        if let io = ioServiceFor(displayID: CGMainDisplayID()) {
            let ok = IODisplaySetFloatParameter(io, 0, kIODisplayBrightnessKey as CFString, clamped) == kIOReturnSuccess
            IOObjectRelease(io)
            reply(ok)
            return
        }
        reply(false)
    }

    // MARK: - Private helpers for DisplayServices / IOKit access
    private func displayServicesGetBrightness(displayID: CGDirectDisplayID, out: inout Float) -> Bool {
        guard let sym = dlsym(DisplayServicesHandle.handle, "DisplayServicesGetBrightness") else { return false }
        typealias Fn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
        let fn = unsafeBitCast(sym, to: Fn.self)
        var tmp: Float = 0
        let r = fn(displayID, &tmp)
        if r == 0 { out = tmp; return true }
        return false
    }

    private func displayServicesSetBrightness(displayID: CGDirectDisplayID, value: Float) -> Bool {
        guard let sym = dlsym(DisplayServicesHandle.handle, "DisplayServicesSetBrightness") else { return false }
        typealias Fn = @convention(c) (CGDirectDisplayID, Float) -> Int32
        let fn = unsafeBitCast(sym, to: Fn.self)
        return fn(displayID, value) == 0
    }

    private func ioServiceFor(displayID: CGDirectDisplayID) -> io_service_t? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IODisplayConnect"), &iterator) == kIOReturnSuccess else { return nil }
        defer { IOObjectRelease(iterator) }

        while case let service = IOIteratorNext(iterator), service != 0 {
            let info = IODisplayCreateInfoDictionary(service, 0).takeRetainedValue() as NSDictionary
            if let vendorID = info[kDisplayVendorID] as? UInt32,
               let productID = info[kDisplayProductID] as? UInt32,
               vendorID == CGDisplayVendorNumber(displayID),
               productID == CGDisplayModelNumber(displayID) {
                return service
            }
            IOObjectRelease(service)
        }
        return nil
    }

    // MARK: - Helper handle for private framework
    private enum DisplayServicesHandle {
        static let handle: UnsafeMutableRawPointer? = {
            let paths = [
                "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices",
                "/System/Library/PrivateFrameworks/DisplayServices.framework/Versions/Current/DisplayServices"
            ]
            for p in paths {
                if let h = dlopen(p, RTLD_LAZY) { return h }
            }
            return nil
        }()
    }
}
