//
//  ReviewFixTests.swift
//  boringNotchTests
//
//  Regression tests for bugs found in the whole-repo code review.
//

import CoreMedia
import XCTest
@testable import Mildly_Interesting_Notch

final class ReviewFixTests: XCTestCase {
    private func t(_ seconds: Double) -> CMTime { CMTime(seconds: seconds, preferredTimescale: 600) }

    // A still screen sends no new video frames, so the recording must still run to the last audio.
    func testRecordingEndsAtTheLatestThingWritten() {
        let end = RecordingEngine.sessionEnd(start: t(100), video: t(105), systemAudio: t(125), microphone: .invalid)
        XCTAssertEqual(end.seconds, 125, accuracy: 0.001)
        XCTAssertEqual(RecordingEngine.sessionEnd(start: t(100), video: t(130), systemAudio: t(125), microphone: t(128)).seconds, 130, accuracy: 0.001)
    }

    func testRecordingWithNoFramesEndsAtItsStart() {
        let end = RecordingEngine.sessionEnd(start: t(100), video: .invalid, systemAudio: .invalid, microphone: .invalid)
        XCTAssertEqual(end.seconds, 100, accuracy: 0.001)
    }

    func testDroppedFileNamesCannotEscapeTheirFolder() {
        XCTAssertEqual(TemporaryFileStorageService.safeFilename("../../etc/passwd"), "passwd")
        XCTAssertEqual(TemporaryFileStorageService.safeFilename("a/b/c.txt"), "c.txt")
        XCTAssertEqual(TemporaryFileStorageService.safeFilename("..\\..\\x.png"), "x.png")
        XCTAssertEqual(TemporaryFileStorageService.safeFilename(".."), "Dropped File")
        XCTAssertEqual(TemporaryFileStorageService.safeFilename(nil), "Dropped File")
        XCTAssertEqual(TemporaryFileStorageService.safeFilename(".hidden"), "hidden")
        XCTAssertEqual(TemporaryFileStorageService.safeFilename("report: final.pdf"), "report- final.pdf")
        XCTAssertLessThanOrEqual(TemporaryFileStorageService.safeFilename(String(repeating: "a", count: 500)).count, 120)
    }

    func testWeblocEscapesTheURL() {
        XCTAssertEqual(TemporaryFileStorageService.xmlEscaped("https://x.com/?a=1&b=2"), "https://x.com/?a=1&amp;b=2")
        XCTAssertEqual(TemporaryFileStorageService.xmlEscaped("<\"'>"), "&lt;&quot;&apos;&gt;")
    }

    func testAnUnreadableBookmarkIsNotTreatedAsAnUnpluggedDrive() {
        XCTAssertFalse(ShelfStateViewModel.isOnUnmountedVolume(bookmark: Data([1, 2, 3])))
    }

    func testABookmarkOnTheStartupDiskIsNotOnAnUnmountedVolume() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("bm-\(UUID().uuidString).txt")
        try "x".write(to: file, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: file) }
        let data = try file.bookmarkData()
        XCTAssertFalse(ShelfStateViewModel.isOnUnmountedVolume(bookmark: data))
    }
}
