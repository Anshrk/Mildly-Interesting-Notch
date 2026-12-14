//
//  ClipboardItemTests.swift
//  boringNotchTests
//
//  Clipboard history is saved to history.json, so the item must survive
//  being encoded and decoded the same way the manager does it.
//

import XCTest
@testable import Mildly_Interesting_Notch

final class ClipboardItemTests: XCTestCase {
    private func roundTrip(_ item: ClipboardItem) throws -> ClipboardItem {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(ClipboardItem.self, from: encoder.encode(item))
    }

    func testTextItemSurvivesSaving() throws {
        let item = ClipboardItem(
            id: UUID(), kind: .text, text: "héllo 😀\nsecond line", imageFile: nil,
            date: Date(timeIntervalSince1970: 1_800_000_000)
        )
        XCTAssertEqual(try roundTrip(item), item)
    }

    func testImageItemSurvivesSaving() throws {
        let item = ClipboardItem(
            id: UUID(), kind: .image, text: nil, imageFile: "abc.png",
            date: Date(timeIntervalSince1970: 1_800_000_000)
        )
        XCTAssertEqual(try roundTrip(item), item)
    }

    func testUnknownKindFailsToDecodeInsteadOfGuessing() {
        let json = #"{"id":"6F0C1F6E-0000-4000-8000-000000000000","kind":"video","date":"2026-01-01T00:00:00Z"}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        XCTAssertThrowsError(try decoder.decode(ClipboardItem.self, from: Data(json.utf8)))
    }
}

final class ClipboardFilesTests: XCTestCase {
    private func files(_ names: [String]) -> ClipboardItem {
        ClipboardItem(
            id: UUID(), kind: .files, text: nil, imageFile: nil, date: Date(timeIntervalSince1970: 1_800_000_000),
            fileURLs: names.map { URL(fileURLWithPath: "/Users/someone/Desktop/\($0)").absoluteString }
        )
    }

    func testOneFileShowsItsName() {
        XCTAssertEqual(files(["holiday photo.png"]).fileSummary, "holiday photo.png")
    }

    func testSeveralFilesShowTheFirstNameAndHowManyMore() {
        XCTAssertEqual(files(["a.png", "b.png", "c.pdf"]).fileSummary, "a.png and 2 more")
    }

    func testNoFilesFallsBackToAGenericLabel() {
        XCTAssertEqual(files([]).fileSummary, "Files")
    }

    func testFileItemsSurviveSavingWithTheirLocations() throws {
        let item = files(["a b.png", "ü.txt"])
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let back = try decoder.decode(ClipboardItem.self, from: encoder.encode(item))
        XCTAssertEqual(back, item)
        XCTAssertEqual(back.fileURLs?.compactMap { URL(string: $0)?.path },
                       ["/Users/someone/Desktop/a b.png", "/Users/someone/Desktop/ü.txt"])
    }

    func testTheStoredFolderSurvivesSaving() throws {
        var item = files(["a.png"])
        item.storedFolder = "ABC-123"
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try decoder.decode(ClipboardItem.self, from: encoder.encode(item)).storedFolder, "ABC-123")
    }

    func testHistorySavedBeforeFilesExistedStillLoads() throws {
        let old = #"[{"id":"6F0C1F6E-0000-4000-8000-000000000001","kind":"text","text":"hi","date":"2026-01-01T00:00:00Z"}]"#
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let items = try decoder.decode([ClipboardItem].self, from: Data(old.utf8))
        XCTAssertEqual(items.count, 1)
        XCTAssertNil(items[0].fileURLs)
    }
}
