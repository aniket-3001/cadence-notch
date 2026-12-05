//
//  AppleMusicLibrary.swift
//  Searches the songs in your Music library and plays one, through Music's scripting.
//
//  Apple offers no way to start an arbitrary Apple Music catalog song from another app without a
//  paid developer account, so this covers only songs already in your library. Playing a library
//  song does not bring Music to the front.
//

import Foundation

enum AppleMusicLibrary {
    enum LibraryError: Error {
        case notAllowed
        case failed
    }

    private static let maxResults = 25

    static func search(_ text: String) async throws -> [SongResult] {
        let script = """
        tell application "Music"
            set hits to search library playlist 1 for "\(escaped(text))" only all
            set out to {}
            if hits is not missing value then
                repeat with i from 1 to (count of hits)
                    if i > \(maxResults) then exit repeat
                    set t to item i of hits
                    set end of out to {persistent ID of t, name of t, artist of t, album of t, (duration of t) as integer}
                end repeat
            end if
            return out
        end tell
        """
        let descriptor = try await run(script)
        guard let list = descriptor, list.numberOfItems > 0 else { return [] }
        return (1...list.numberOfItems).compactMap { index -> SongResult? in
            guard let row = list.atIndex(index), row.numberOfItems >= 5,
                  let id = row.atIndex(1)?.stringValue, !id.isEmpty
            else { return nil }
            let seconds = Int(row.atIndex(5)?.int32Value ?? 0)
            let album = row.atIndex(4)?.stringValue.flatMap { $0.isEmpty ? nil : $0 }
            return SongResult(
                id: id,
                title: row.atIndex(2)?.stringValue ?? "Unknown",
                artist: row.atIndex(3)?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? "Unknown artist",
                album: album,
                duration: seconds > 0 ? String(format: "%d:%02d", seconds / 60, seconds % 60) : nil,
                source: .appleMusicLibrary
            )
        }
    }

    /// Plays the song. Returns false if Music couldn't find or start it.
    static func play(_ song: SongResult) async -> Bool {
        // The persistent id only ever contains hex digits; refuse anything else.
        guard song.id.allSatisfy(\.isHexDigit) else { return false }
        let script = """
        tell application "Music"
            play (first track of library playlist 1 whose persistent ID is "\(song.id)")
        end tell
        """
        return (try? await run(script)) != nil
    }

    private static func run(_ script: String) async throws -> NSAppleEventDescriptor? {
        do {
            return try await AppleScriptHelper.execute(script)
        } catch let error as NSError {
            // -1743: the user has not allowed Cadence to control Music.
            let info = error.userInfo["NSAppleScriptErrorNumber"] as? Int
            throw info == -1743 ? LibraryError.notAllowed : LibraryError.failed
        }
    }

    // MARK: - Next / previous

    /// Music plays a song started from a script on its own, with nothing queued after it, so
    /// its Next and Previous buttons do nothing. We remember the list the song was picked from
    /// (the search results on screen) and step through it ourselves.
    @MainActor static var queue: [String] = []

    /// Moves to the next (`offset` 1) or previous (-1) song of the remembered list.
    /// Returns false when the current song isn't from it, so the normal command should run.
    @MainActor
    static func step(_ offset: Int) async -> Bool {
        guard !queue.isEmpty,
              let current = try? await run("tell application \"Music\" to return persistent ID of current track")?.stringValue,
              let index = queue.firstIndex(of: current) else { return false }

        // Like the real Previous button: past the first few seconds it restarts the song.
        if offset < 0,
           let seconds = try? await run("tell application \"Music\" to return player position")?.doubleValue,
           seconds > 3 {
            _ = try? await run("tell application \"Music\" to set player position to 0")
            return true
        }

        let target = index + offset
        guard queue.indices.contains(target) else { return true }   // end of the list: stay put
        let id = queue[target]
        guard id.allSatisfy(\.isHexDigit) else { return false }
        return (try? await run("""
        tell application "Music"
            play (first track of library playlist 1 whose persistent ID is "\(id)")
        end tell
        """)) != nil
    }

    /// Makes text safe to place inside an AppleScript string.
    private static func escaped(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
    }
}
