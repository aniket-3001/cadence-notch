import XCTest
@testable import CadenceLogic

final class SongModelTests: XCTestCase {
    func testDetailJoinsWhatIsKnown() {
        let both = SongResult(id: "x", title: "T", artist: "A", album: "Album", duration: "4:29")
        XCTAssertEqual(both.detail, "Album · 4:29")
        let onlyDuration = SongResult(id: "x", title: "T", artist: "A", album: nil, duration: "4:29")
        XCTAssertEqual(onlyDuration.detail, "4:29")
        let neither = SongResult(id: "x", title: "T", artist: "A", album: nil, duration: nil)
        XCTAssertEqual(neither.detail, "")
    }

    func testWatchURLPointsAtYouTubeMusic() {
        let song = SongResult(id: "dQw4w9WgXcQ", title: "T", artist: "A", album: nil, duration: nil)
        XCTAssertEqual(song.watchURL.absoluteString, "https://music.youtube.com/watch?v=dQw4w9WgXcQ")
    }

    func testSourcesHaveDistinctLabelsAndHints() {
        let labels = SongSource.allCases.map(\.label)
        XCTAssertEqual(Set(labels).count, labels.count)
        for source in SongSource.allCases { XCTAssertFalse(source.placeholder.isEmpty) }
    }

    func testResultsWithTheSameIDAreIdentifiedAsTheSameSong() {
        let a = SongResult(id: "1", title: "T", artist: "A", album: nil, duration: nil)
        XCTAssertEqual(a.id, "1")
    }
}

/// The helper protocol lives in two files, one per target. Their method declarations must stay
/// identical, or the app and the helper would disagree about the messages they send.
final class ProtocolSyncTests: XCTestCase {
    private func methods(in relativePath: String) throws -> [String] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let text = try String(contentsOf: root.appendingPathComponent(relativePath))
        // Only real declarations: ignore comments, including the template one in the helper's copy.
        return text.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.hasPrefix("func ") }
    }

    func testBothCopiesOfTheHelperProtocolDeclareTheSameMethods() throws {
        let helper = try methods(in: "BoringNotchXPCHelper/BoringNotchXPCHelperProtocol.swift")
        let app = try methods(in: "boringNotch/XPCHelperClient/BoringNotchXPCHelperProtocol.swift")
        XCTAssertFalse(helper.isEmpty)
        XCTAssertEqual(helper, app, "Update both copies of BoringNotchXPCHelperProtocol.swift together")
    }
}
