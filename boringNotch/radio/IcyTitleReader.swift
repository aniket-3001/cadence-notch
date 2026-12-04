//
//  IcyTitleReader.swift
//  Reads the "now playing" title that Shoutcast/Icecast radio streams embed in the audio.
//
//  AVPlayer does not surface these titles for plain MP3/AAC streams, so this opens the
//  stream a second time, asks for metadata with `Icy-MetaData: 1`, reads just far enough
//  to find the first title block (a few tens of KB) and disconnects.
//

import Foundation

enum IcyTitleReader {
    private static let userAgent = "Cadence/0.1 (macOS notch focus app)"

    /// Returns the current "Artist - Title", or nil if the stream does not send one.
    static func currentTitle(for url: URL) async -> String? {
        var request = URLRequest(url: url)
        request.setValue("1", forHTTPHeaderField: "Icy-MetaData")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 10

        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }

        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse,
                  let metaint = Int(http.value(forHTTPHeaderField: "icy-metaint") ?? ""),
                  metaint > 0, metaint <= 200_000 else { return nil }

            var index = 0
            var lengthByte: UInt8?
            var block = [UInt8]()
            var blockLength = 0
            for try await byte in bytes {
                if index < metaint {
                    index += 1
                    continue
                }
                if lengthByte == nil {
                    lengthByte = byte
                    blockLength = Int(byte) * 16
                    if blockLength == 0 { return nil }      // no title change in this block
                    continue
                }
                block.append(byte)
                if block.count >= blockLength { break }
            }
            return parse(block)
        } catch {
            return nil
        }
    }

    static func parse(_ block: [UInt8]) -> String? {
        let text = String(decoding: block, as: UTF8.self)
        guard let start = text.range(of: "StreamTitle='") else { return nil }
        let rest = text[start.upperBound...]
        guard let end = rest.range(of: "';") ?? rest.range(of: "'\u{0}") else {
            let trimmed = rest.trimmingCharacters(in: CharacterSet(charactersIn: "'\u{0} "))
            return trimmed.isEmpty ? nil : trimmed
        }
        let title = rest[..<end.lowerBound].trimmingCharacters(in: .whitespaces)
        return title.isEmpty ? nil : title
    }
}
