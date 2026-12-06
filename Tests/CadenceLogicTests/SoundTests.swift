import XCTest
@testable import CadenceLogic

final class AmbientSoundTests: XCTestCase {
    func testEverySoundExceptOffBelongsToExactlyOneCategory() {
        for sound in AmbientSound.allCases where sound != .off {
            XCTAssertNotNil(sound.category, "\(sound) has no category")
        }
        XCTAssertNil(AmbientSound.off.category)
        let listed = AmbientSound.Category.allCases.flatMap { AmbientSound.sounds(in: $0) }
        XCTAssertEqual(Set(listed), Set(AmbientSound.allCases.filter { $0 != .off }))
        XCTAssertEqual(listed.count, Set(listed).count, "a sound appears in two categories")
    }

    func testEveryCategoryHasSounds() {
        for category in AmbientSound.Category.allCases {
            XCTAssertFalse(AmbientSound.sounds(in: category).isEmpty, "\(category) is empty")
        }
    }

    func testEverySoundHasAnIconAndAUniqueName() {
        let names = AmbientSound.allCases.map(\.rawValue)
        XCTAssertEqual(Set(names).count, names.count)
        for sound in AmbientSound.allCases { XCTAssertFalse(sound.icon.isEmpty) }
    }
}

final class NoiseSourceTests: XCTestCase {
    private let sampleRate = 44_100.0

    /// Renders `seconds` of a sound and returns every sample of both channels.
    private func render(_ sound: AmbientSound, seconds: Double = 3) -> (left: [Float], right: [Float]) {
        let source = NoiseSource(sampleRate: sampleRate)
        var left = [Float](), right = [Float]()
        for _ in 0..<Int(sampleRate * seconds) {
            let (l, r) = source.next(sound)
            left.append(l); right.append(r)
        }
        return (left, right)
    }

    private func rms(_ samples: [Float]) -> Float {
        sqrt(samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count))
    }

    private let synthesised = AmbientSound.allCases.filter { ![.off, .rain, .forest].contains($0) }

    func testSynthesisedSoundsNeverProduceInvalidOrClippingSamples() {
        for sound in synthesised {
            let (l, r) = render(sound)
            for sample in l + r {
                XCTAssertTrue(sample.isFinite, "\(sound) produced a non-finite sample")
                XCTAssertLessThanOrEqual(abs(sample), 1.0, "\(sound) clips")
            }
        }
    }

    func testSynthesisedSoundsAreAudibleButNotLoud() {
        for sound in synthesised {
            let level = rms(render(sound).left)
            XCTAssertGreaterThan(level, 0.005, "\(sound) is practically silent")
            XCTAssertLessThan(level, 0.5, "\(sound) is too loud")
        }
    }

    func testOffAndRecordedSoundsAreSilentInTheSynth() {
        for sound in [AmbientSound.off, .rain, .forest] {
            let (l, r) = render(sound, seconds: 0.1)
            XCTAssertTrue((l + r).allSatisfy { $0 == 0 }, "\(sound)")
        }
    }

    func testNightAndAlphaAreTrueStereo() {
        for sound in [AmbientSound.night, .alpha] {
            let (l, r) = render(sound)
            XCTAssertNotEqual(l, r, "\(sound) should differ between the ears")
        }
    }

    func testSoundsDoNotLoopOnAShortCycle() {
        // A repeating buffer would make the first second match a later second exactly.
        let second = Int(sampleRate)
        for sound in synthesised {
            let left = render(sound, seconds: 3).left
            XCTAssertNotEqual(Array(left[0..<second]), Array(left[second..<(2 * second)]), "\(sound) repeats")
        }
    }
}
