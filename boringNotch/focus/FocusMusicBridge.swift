//
//  FocusMusicBridge.swift
//  Connects the focus timer and the radio player to the app's other music.
//

import Combine
import Foundation

extension MusicManager: FocusMusicControlling {}

/// Lets the timer's Music toggle control either the built-in radio or the external music app
/// (Spotify, Apple Music, YouTube Music...), whichever the user used most recently.
@MainActor
final class FocusMusicRouter: FocusMusicControlling {
    private let radio = RadioPlayer.shared
    private let external = MusicManager.shared
    private var externalLastPlayedAt: Date = .distantPast
    private var bag = Set<AnyCancellable>()

    init() {
        external.$isPlaying
            .removeDuplicates()
            .sink { [weak self] playing in
                if playing { self?.externalLastPlayedAt = Date() }
            }
            .store(in: &bag)
    }

    var isPlaying: Bool { radio.isPlaying || external.isPlaying }

    func play() {
        if radio.hasSelection && radio.lastStartedAt >= externalLastPlayedAt {
            radio.play()
        } else {
            external.play()
        }
    }

    func pause() {
        if radio.isPlaying { radio.pause() }
        if external.isPlaying { external.pause() }
    }
}

extension FocusManager {
    static func defaultMusic() -> FocusMusicControlling? { FocusMusicRouter() }
}

enum RadioMusicBridge {
    /// Starting a radio station pauses whatever the music app was playing, so they don't overlap.
    @MainActor static func install() {
        RadioPlayer.shared.willStartPlaying = {
            if MusicManager.shared.isPlaying { MusicManager.shared.pause() }
        }
    }
}
