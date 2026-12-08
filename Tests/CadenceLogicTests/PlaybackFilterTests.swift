import XCTest
@testable import CadenceLogic

final class PlaybackFilterTests: XCTestCase {
    func testShortArtistlessBrowserClipIsIgnored() {
        XCTAssertTrue(PlaybackFilter.isBrowserClip(bundle: "com.apple.Safari", artist: "", duration: 26))
        XCTAssertTrue(PlaybackFilter.isBrowserClip(bundle: "com.google.Chrome", artist: "  ", duration: 59))
    }

    func testLongVideosAndVideosWithAChannelAreKept() {
        XCTAssertFalse(PlaybackFilter.isBrowserClip(bundle: "com.apple.Safari", artist: "", duration: 1736))
        XCTAssertFalse(PlaybackFilter.isBrowserClip(bundle: "com.apple.Safari", artist: "ONE MUFC", duration: 26))
        XCTAssertFalse(PlaybackFilter.isBrowserClip(bundle: "com.apple.Safari", artist: "", duration: 60))
    }

    func testMusicAppsAreNeverFiltered() {
        for app in ["com.apple.Music", "com.spotify.client", "com.google.Chrome.app.cinhimbnkkaeohfgghhklpknlkffjgod"] {
            XCTAssertFalse(PlaybackFilter.isBrowserClip(bundle: app, artist: "", duration: 20), app)
        }
    }

    func testUnknownLengthIsNotTreatedAsAClip() {
        XCTAssertFalse(PlaybackFilter.isBrowserClip(bundle: "com.apple.Safari", artist: "", duration: 0))
    }
}
