import XCTest
@testable import CadenceLogic

final class FocusCycleTests: XCTestCase {
    func testStartsOnFocusWithNoRounds() {
        let cycle = FocusCycle()
        XCTAssertEqual(cycle.phase, .focus)
        XCTAssertEqual(cycle.completedRounds, 0)
    }

    func testFocusIsFollowedByShortBreakUntilTheLastRound() {
        var cycle = FocusCycle()
        let preset = FocusPreset.classic   // long break after 4 rounds
        for round in 1..<preset.roundsBeforeLongBreak {
            cycle.advance(for: preset)
            XCTAssertEqual(cycle.phase, .shortBreak, "round \(round)")
            XCTAssertEqual(cycle.completedRounds, round)
            cycle.advance(for: preset)
            XCTAssertEqual(cycle.phase, .focus)
        }
    }

    func testLongBreakComesAfterTheConfiguredNumberOfRoundsThenRoundsReset() {
        var cycle = FocusCycle()
        let preset = FocusPreset.deep   // 3 rounds
        for _ in 0..<(preset.roundsBeforeLongBreak - 1) {
            cycle.advance(for: preset)   // focus -> short break
            cycle.advance(for: preset)   // break -> focus
        }
        cycle.advance(for: preset)       // last focus
        XCTAssertEqual(cycle.phase, .longBreak)
        XCTAssertEqual(cycle.completedRounds, preset.roundsBeforeLongBreak)
        cycle.advance(for: preset)       // long break ends
        XCTAssertEqual(cycle.phase, .focus)
        XCTAssertEqual(cycle.completedRounds, 0)
    }

    func testNextPhaseDoesNotChangeTheCycle() {
        let cycle = FocusCycle()
        _ = cycle.nextPhase(for: .classic)
        XCTAssertEqual(cycle.phase, .focus)
        XCTAssertEqual(cycle.completedRounds, 0)
    }

    func testResetGoesBackToTheStart() {
        var cycle = FocusCycle()
        cycle.advance(for: .classic)
        cycle.reset()
        XCTAssertEqual(cycle.phase, .focus)
        XCTAssertEqual(cycle.completedRounds, 0)
    }

    func testDurationsMatchThePreset() {
        var cycle = FocusCycle()
        let preset = FocusPreset.classic
        XCTAssertEqual(cycle.duration(for: preset), 25 * 60)
        cycle.advance(for: preset)
        XCTAssertEqual(cycle.duration(for: preset), 5 * 60)
    }

    func testOnlyFocusIsNotABreak() {
        XCTAssertFalse(FocusPhase.focus.isBreak)
        XCTAssertTrue(FocusPhase.shortBreak.isBreak)
        XCTAssertTrue(FocusPhase.longBreak.isBreak)
    }
}

final class FocusPresetTests: XCTestCase {
    func testPresetsHaveUniqueIDs() {
        let ids = FocusPreset.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
    }

    func testUnknownIDFallsBackToClassic() {
        XCTAssertEqual(FocusPreset.preset(withID: "nonsense"), .classic)
    }

    func testKnownIDIsFound() {
        XCTAssertEqual(FocusPreset.preset(withID: FocusPreset.deep.id), .deep)
    }

    func testEveryPresetHasSensibleLengths() {
        for preset in FocusPreset.all {
            XCTAssertGreaterThan(preset.focusMinutes, preset.breakMinutes)
            XCTAssertGreaterThanOrEqual(preset.longBreakMinutes, preset.breakMinutes)
            XCTAssertGreaterThan(preset.roundsBeforeLongBreak, 0)
        }
    }
}

final class FocusDayStatsTests: XCTestCase {
    func testKeyIsAFixedFormatDate() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = calendar.date(from: DateComponents(year: 2026, month: 3, day: 9, hour: 12))!
        XCTAssertEqual(FocusDayStats.key(for: date), "2026-03-09")
    }

    func testStatsSurviveEncodingAndDecoding() throws {
        let stats = FocusDayStats(day: "2026-03-09", focusSeconds: 1500, sessions: 1)
        let decoded = try JSONDecoder().decode(FocusDayStats.self, from: JSONEncoder().encode(stats))
        XCTAssertEqual(decoded.day, stats.day)
        XCTAssertEqual(decoded.focusSeconds, 1500)
        XCTAssertEqual(decoded.sessions, 1)
    }
}
