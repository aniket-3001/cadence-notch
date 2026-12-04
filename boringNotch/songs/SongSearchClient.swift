//
//  SongSearchClient.swift
//  Searches songs on YouTube Music, the same way its own web page does.
//
//  This uses YouTube Music's public web search, which is not an official, documented API,
//  so it can change without notice. Only the text you type is sent. No account, key or
//  cookie is used.
//

import Foundation

actor SongSearchClient {
    static let shared = SongSearchClient()

    private let endpoint = URL(string: "https://music.youtube.com/youtubei/v1/search?prettyPrint=false")!
    /// The web page's own filter for "Songs" only.
    private let songsFilter = "EgWKAQIIAWoKEAkQBRAKEAMQBA=="
    private let session: URLSession

    init(session: URLSession? = nil) {
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 12
            self.session = URLSession(configuration: config)
        }
    }

    enum SongSearchError: Error { case badResponse }

    func search(_ text: String, limit: Int = 20) async throws -> [SongResult] {
        let body: [String: Any] = [
            "context": ["client": ["clientName": "WEB_REMIX", "clientVersion": "1.20240101.01.00", "hl": "en", "gl": "US"]],
            "query": text,
            "params": songsFilter,
        ]
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("https://music.youtube.com", forHTTPHeaderField: "Origin")
        request.setValue("Cadence/0.1 (macOS notch focus app)", forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw SongSearchError.badResponse
        }
        return Array(try Self.parse(data).prefix(limit))
    }

    // MARK: - Parsing

    /// Pulls songs out of the response. Kept separate so it can be tested on saved responses.
    static func parse(_ data: Data) throws -> [SongResult] {
        let root = try JSONSerialization.jsonObject(with: data)
        var seen = Set<String>()
        var songs: [SongResult] = []
        for item in renderers(in: root) {
            guard let id = (item["playlistItemData"] as? [String: Any])?["videoId"] as? String,
                  seen.insert(id).inserted,
                  let columns = item["flexColumns"] as? [[String: Any]], columns.count >= 2,
                  let title = runs(of: columns[0]).joined().nonEmpty else { continue }
            let parts = subtitleParts(from: runs(of: columns[1]))
            guard let artist = parts.first else { continue }
            let rest = Array(parts.dropFirst())
            let duration = rest.last.flatMap { isDuration($0) ? $0 : nil }
            let album = rest.first.flatMap { $0 == duration ? nil : $0 }
            songs.append(SongResult(id: id, title: title, artist: artist, album: album, duration: duration))
        }
        return songs
    }

    private static func renderers(in node: Any) -> [[String: Any]] {
        var found: [[String: Any]] = []
        if let dict = node as? [String: Any] {
            if let item = dict["musicResponsiveListItemRenderer"] as? [String: Any] { found.append(item) }
            for value in dict.values { found += renderers(in: value) }
        } else if let array = node as? [Any] {
            for value in array { found += renderers(in: value) }
        }
        return found
    }

    private static func runs(of column: [String: Any]) -> [String] {
        let text = (column["musicResponsiveListItemFlexColumnRenderer"] as? [String: Any])?["text"] as? [String: Any]
        return (text?["runs"] as? [[String: Any]])?.compactMap { $0["text"] as? String } ?? []
    }

    /// Splits "Artist", " • ", "Album", " • ", "4:29" into its pieces.
    private static func subtitleParts(from runs: [String]) -> [String] {
        runs.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "•" }
    }

    private static func isDuration(_ text: String) -> Bool {
        text.range(of: #"^\d{1,2}(:\d{2}){1,2}$"#, options: .regularExpression) != nil
    }
}

private extension String {
    var nonEmpty: String? { trimmingCharacters(in: .whitespaces).isEmpty ? nil : self }
}
