//
//  StoreLocationTests.swift
//  boringNotchTests
//
//  The default save folders. They must point at the real home folder (the
//  sandbox hides it from FileManager) and use the project's folder names,
//  which the README documents.
//

import XCTest
@testable import Mildly_Interesting_Notch

final class StoreLocationTests: XCTestCase {
    func testScreenshotFolderIsUnderPictures() throws {
        let folder = try XCTUnwrap(ScreenshotStore.defaultFolder)
        XCTAssertTrue(folder.path.hasSuffix("/Pictures/Mildly Interesting Notch/Screenshots"), folder.path)
    }

    func testRecordingFolderIsUnderMovies() throws {
        let folder = try XCTUnwrap(RecordingStore.defaultFolder)
        XCTAssertTrue(folder.path.hasSuffix("/Movies/Mildly Interesting Notch"), folder.path)
    }

    func testFoldersAreNotInsideTheSandboxContainer() throws {
        for folder in [ScreenshotStore.defaultFolder, RecordingStore.defaultFolder] {
            let path = try XCTUnwrap(folder).path
            XCTAssertFalse(path.contains("/Library/Containers/"), path)
        }
    }
}
