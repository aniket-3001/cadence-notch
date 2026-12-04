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

    /// The sandboxed app cannot hand a web link to the YouTube Music app (macOS refuses links to apps
    /// that don't declare web links, for sandboxed callers only), so this helper does it, using Chrome's
    /// own way of opening an address inside an installed Chrome app.
    /// It only ever opens `https://music.youtube.com/watch?v=<song id>`, never any other address.
    /// The old YouTube Music app is closed first, so a new song replaces the old one instead of playing with it.
    /// Once the song is playing, the app is hidden so it doesn't sit on the user's screen.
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
        let chromeArguments = [
            "--app-id=\(appID)",
            "--app-launch-url-for-shortcuts-menu-item=https://music.youtube.com/watch?v=\(videoID)",
        ]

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

        let chromeIsRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.google.Chrome").isEmpty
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

        // The YouTube Music app opens a window and takes the screen, and it only starts the song once
        // that window is up. So: wait until the song is really playing, then hide the app (the music
        // keeps playing) and hand the screen back to the app the user was in.
        // Without this, macOS may stop this helper as idle before the app has been hidden.
        ProcessInfo.processInfo.disableSuddenTermination()
        DispatchQueue.global().async {
            defer { ProcessInfo.processInfo.enableSuddenTermination() }
            let launchedAt = Date()
            while Date().timeIntervalSince(launchedAt) < 25 {
                Thread.sleep(forTimeInterval: 0.25)
                // Under about 2.5 seconds, audio is more likely something else playing in Chrome.
                guard Date().timeIntervalSince(launchedAt) >= 2.5, Self.chromeIsPlayingAudio() else { continue }
                guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: appBundleID).first else { return }
                if Self.hasVisibleWindow(processID: app.processIdentifier) {
                    app.hide()       // it ignores this for a moment while it is still starting, so keep trying
                    continue
                }
                let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
                if !restoreFocusTo.isEmpty, front != restoreFocusTo { _ = Self.run(["-b", restoreFocusTo]) }
                return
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

    private static func hasVisibleWindow(processID: pid_t) -> Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { window in
            guard (window[kCGWindowOwnerPID as String] as? Int32) == processID,
                  (window[kCGWindowLayer as String] as? Int) == 0,
                  let bounds = window[kCGWindowBounds as String] as? [String: CGFloat] else { return false }
            return (bounds["Width"] ?? 0) > 300 && (bounds["Height"] ?? 0) > 300
        }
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
