//
//  FocusMusicBridge.swift
//  Connects the focus timer to the app's music player.
//

import Foundation

extension MusicManager: FocusMusicControlling {}

extension FocusManager {
    static func defaultMusic() -> FocusMusicControlling? { MusicManager.shared }
}
