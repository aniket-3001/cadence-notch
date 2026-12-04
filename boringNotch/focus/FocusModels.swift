//
//  FocusModels.swift
//  Pomodoro focus feature: phases, presets and the round cycle.
//
//  The cycle design (focus → break, long break after N rounds, rounds reset
//  each day) is modelled on the MIT-licensed Oak project (jellydn/oak).
//  See THIRD_PARTY_LICENSES.
//

import Foundation

enum FocusPhase: String, Codable {
    case focus
    case shortBreak
    case longBreak

    var title: String {
        switch self {
        case .focus: "Focus"
        case .shortBreak: "Short break"
        case .longBreak: "Long break"
        }
    }

    var isBreak: Bool { self != .focus }
}

enum FocusRunState {
    case idle
    case running
    case paused
}

struct FocusPreset: Identifiable, Hashable {
    let id: String
    let name: String
    let focusMinutes: Int
    let breakMinutes: Int
    let longBreakMinutes: Int
    let roundsBeforeLongBreak: Int

    static let classic = FocusPreset(
        id: "25-5", name: "25 / 5",
        focusMinutes: 25, breakMinutes: 5, longBreakMinutes: 15, roundsBeforeLongBreak: 4
    )
    static let deep = FocusPreset(
        id: "50-10", name: "50 / 10",
        focusMinutes: 50, breakMinutes: 10, longBreakMinutes: 20, roundsBeforeLongBreak: 3
    )
    static let all: [FocusPreset] = [.classic, .deep]

    static func preset(withID id: String) -> FocusPreset {
        all.first { $0.id == id } ?? .classic
    }
}

/// Tracks which phase comes next. Pure value type so it is easy to test.
struct FocusCycle {
    private(set) var phase: FocusPhase = .focus
    private(set) var completedRounds: Int = 0

    /// Phase that follows `phase` once it finishes (does not mutate).
    func nextPhase(for preset: FocusPreset) -> FocusPhase {
        switch phase {
        case .focus:
            return (completedRounds + 1) >= preset.roundsBeforeLongBreak ? .longBreak : .shortBreak
        case .shortBreak, .longBreak:
            return .focus
        }
    }

    /// Finishes the current phase and moves to the next one.
    mutating func advance(for preset: FocusPreset) {
        let next = nextPhase(for: preset)
        switch phase {
        case .focus: completedRounds += 1
        case .longBreak: completedRounds = 0
        case .shortBreak: break
        }
        phase = next
    }

    mutating func reset() {
        phase = .focus
        completedRounds = 0
    }

    func duration(for preset: FocusPreset) -> Int {
        switch phase {
        case .focus: preset.focusMinutes * 60
        case .shortBreak: preset.breakMinutes * 60
        case .longBreak: preset.longBreakMinutes * 60
        }
    }
}

/// Per-day totals, stored in UserDefaults.
struct FocusDayStats: Codable {
    var day: String        // yyyy-MM-dd
    var focusSeconds: Int
    var sessions: Int

    static func key(for date: Date = Date()) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: date)
    }
}
