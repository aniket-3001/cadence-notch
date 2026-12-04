//
//  RadioModels.swift
//  Internet radio stations, from the free Radio Browser directory (api.radio-browser.info).
//

import Foundation

struct RadioStation: Codable, Identifiable, Hashable {
    /// Radio Browser's `stationuuid`. Stable across all of its servers (the numeric ids are not).
    let id: String
    let name: String
    let streamURL: URL
    let codec: String
    let bitrate: Int
    let tags: [String]
    let isHLS: Bool

    var detail: String {
        var parts: [String] = []
        if let tag = tags.first(where: { !$0.isEmpty }) { parts.append(tag) }
        if bitrate > 0 { parts.append("\(bitrate)k") }
        parts.append(codec.uppercased())
        return parts.joined(separator: " · ")
    }
}

/// Quick-pick searches shown as buttons, for when you don't want to type.
struct RadioPreset: Identifiable, Hashable {
    let id: String
    let title: String
    let tag: String

    static let all: [RadioPreset] = [
        RadioPreset(id: "lofi", title: "Lo-fi", tag: "lofi"),
        RadioPreset(id: "ambient", title: "Ambient", tag: "ambient"),
        RadioPreset(id: "chillout", title: "Chill", tag: "chillout"),
        RadioPreset(id: "jazz", title: "Jazz", tag: "jazz"),
        RadioPreset(id: "classical", title: "Classical", tag: "classical"),
        RadioPreset(id: "piano", title: "Piano", tag: "piano"),
    ]
}

/// JSON shape of one station in a Radio Browser response (only the fields we use).
struct RadioBrowserStationDTO: Decodable {
    let stationuuid: String
    let name: String
    let url: String
    let url_resolved: String?
    let codec: String?
    let bitrate: Int?
    let tags: String?
    let hls: Int?
    let lastcheckok: Int?

    /// Stations AVPlayer can actually play: MP3, AAC/AAC+ and HLS. (It can't play Ogg Vorbis/Opus.)
    var playableStation: RadioStation? {
        guard lastcheckok == 1 else { return nil }
        let codec = (self.codec ?? "").uppercased()
        let isHLS = (hls ?? 0) == 1
        guard isHLS || ["MP3", "AAC", "AAC+"].contains(codec) else { return nil }
        let raw = (url_resolved?.isEmpty == false ? url_resolved! : url)
        guard let streamURL = URL(string: raw), ["http", "https"].contains(streamURL.scheme?.lowercased()) else { return nil }
        let tagList = (tags ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return RadioStation(
            id: stationuuid,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            streamURL: streamURL,
            codec: codec.isEmpty ? (isHLS ? "HLS" : "?") : codec,
            bitrate: bitrate ?? 0,
            tags: tagList,
            isHLS: isHLS
        )
    }
}
