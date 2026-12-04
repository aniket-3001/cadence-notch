//
//  RadioBrowserClient.swift
//  Talks to the free, open Radio Browser directory (https://api.radio-browser.info).
//
//  Follows the directory's usage notes: find servers via all.api.radio-browser.info,
//  pick one at random and fall back to the next, send a descriptive User-Agent, and
//  report a click when the user starts a station. Only the station id is ever sent.
//

import Foundation

actor RadioBrowserClient {
    static let shared = RadioBrowserClient()

    private let userAgent = "Cadence/0.1 (macOS notch focus app)"
    private let fallbackServers = ["de1.api.radio-browser.info"]
    private var servers: [String] = []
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

    enum RadioError: Error { case noServer, badResponse }

    /// Search by free text and/or tag. Results are limited to streams the app can play.
    func search(text: String = "", tag: String = "", limit: Int = 30) async throws -> [RadioStation] {
        var items = [
            URLQueryItem(name: "hidebroken", value: "true"),
            URLQueryItem(name: "order", value: "votes"),
            URLQueryItem(name: "reverse", value: "true"),
            // Ask for extra: some results (Ogg streams) are filtered out below.
            URLQueryItem(name: "limit", value: String(limit * 2)),
        ]
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { items.append(URLQueryItem(name: "name", value: trimmed)) }
        if !tag.isEmpty { items.append(URLQueryItem(name: "tag", value: tag)) }
        let data = try await get(path: "/json/stations/search", query: items)
        let dtos = try JSONDecoder().decode([RadioBrowserStationDTO].self, from: data)
        var seen = Set<String>()
        let stations = dtos.compactMap(\.playableStation).filter { seen.insert($0.id).inserted }
        return Array(stations.prefix(limit))
    }

    /// Tells the directory a station was played; this is how it ranks stations by popularity.
    func reportClick(stationID: String) async {
        _ = try? await get(path: "/json/url/\(stationID)", query: [])
    }

    // MARK: - Networking

    private func get(path: String, query: [URLQueryItem]) async throws -> Data {
        let hosts = await serverList()
        var lastError: Error = RadioError.noServer
        for host in hosts {
            var comps = URLComponents()
            comps.scheme = "https"
            comps.host = host
            comps.path = path
            comps.queryItems = query.isEmpty ? nil : query
            guard let url = comps.url else { continue }
            var request = URLRequest(url: url)
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    lastError = RadioError.badResponse
                    continue
                }
                return data
            } catch {
                lastError = error   // try the next server
            }
        }
        throw lastError
    }

    private func serverList() async -> [String] {
        if !servers.isEmpty { return servers }
        var found: [String] = []
        if let url = URL(string: "https://all.api.radio-browser.info/json/servers") {
            var request = URLRequest(url: url)
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            if let (data, _) = try? await session.data(for: request),
               let list = try? JSONDecoder().decode([ServerDTO].self, from: data) {
                found = Array(Set(list.map(\.name))).shuffled()
            }
        }
        servers = found.isEmpty ? fallbackServers : found
        return servers
    }

    private struct ServerDTO: Decodable { let name: String }
}
