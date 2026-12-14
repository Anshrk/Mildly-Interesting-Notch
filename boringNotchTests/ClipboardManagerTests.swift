//
//  ClipboardManagerTests.swift
//  boringNotchTests
//
//  Copies things onto a private pasteboard and checks what the clipboard history records and what
//  pasting writes back. The real clipboard and the real history are never touched.
//

import AppKit
import XCTest
@testable import Mildly_Interesting_Notch

@MainActor
final class ClipboardManagerTests: XCTestCase {
    private var pasteboard: NSPasteboard!
    private var folder: URL!
    private var manager: ClipboardManager!

    override func setUp() async throws {
        pasteboard = NSPasteboard(name: NSPasteboard.Name("test-\(UUID().uuidString)"))
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("clipboard-test-\(UUID().uuidString)")
        manager = ClipboardManager(pasteboard: pasteboard, directory: folder)
    }

    override func tearDown() async throws {
        pasteboard.releaseGlobally()
        try? FileManager.default.removeItem(at: folder)
    }

    // MARK: - Helpers

    private func file(_ name: String) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try Data("x".utf8).write(to: url)
        return url
    }

    /// What Finder puts on the clipboard when you copy files: the files and, for each, its name as text.
    private func copyLikeFinder(_ urls: [URL]) {
        pasteboard.clearContents()
        let items = urls.map { url -> NSPasteboardItem in
            let item = NSPasteboardItem()
            item.setString(url.absoluteString, forType: .fileURL)
            item.setString(url.lastPathComponent, forType: .string)
            return item
        }
        pasteboard.writeObjects(items)
    }

    private func copyText(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private func filesOnPasteboard() -> [URL] {
        (pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
    }

    // MARK: - Recording

    func testCopyingAFileRecordsTheFileNotJustItsName() throws {
        let url = try file("holiday photo.png")
        copyLikeFinder([url])
        manager.checkPasteboard()
        XCTAssertEqual(manager.items.count, 1)
        XCTAssertEqual(manager.items[0].kind, .files)
        XCTAssertEqual(manager.items[0].fileURLs, [url.absoluteString])
        XCTAssertNil(manager.items[0].text, "the name must not be kept as a separate text item")
    }

    func testCopyingSeveralFilesRecordsAllOfThem() throws {
        let urls = [try file("a.png"), try file("b.png"), try file("c.pdf")]
        copyLikeFinder(urls)
        manager.checkPasteboard()
        XCTAssertEqual(manager.items.count, 1)
        XCTAssertEqual(manager.items[0].fileURLs, urls.map(\.absoluteString))
        XCTAssertEqual(manager.items[0].fileSummary, "a.png and 2 more")
    }

    func testPlainTextIsStillRecordedAsText() {
        copyText("hello there")
        manager.checkPasteboard()
        XCTAssertEqual(manager.items.map(\.kind), [.text])
        XCTAssertEqual(manager.items[0].text, "hello there")
    }

    func testBlankTextIsIgnored() {
        copyText("  \n ")
        manager.checkPasteboard()
        XCTAssertTrue(manager.items.isEmpty)
    }

    func testCopiesFromPasswordManagersAreNeverRecorded() {
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setString("hunter2", forType: .string)
        item.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        pasteboard.writeObjects([item])
        manager.checkPasteboard()
        XCTAssertTrue(manager.items.isEmpty)
    }

    func testAnImageIsRecordedAsAnImage() throws {
        let image = NSImage(size: NSSize(width: 8, height: 8), flipped: false) { rect in
            NSColor.red.setFill(); rect.fill(); return true
        }
        pasteboard.clearContents()
        pasteboard.writeObjects([image])
        manager.checkPasteboard()
        XCTAssertEqual(manager.items.map(\.kind), [.image])
        XCTAssertNotNil(manager.image(for: manager.items[0]))
    }

    func testCopyingTheSameFilesAgainMovesThemToTheTopWithoutDuplicating() throws {
        let a = try file("a.png"), b = try file("b.png")
        copyLikeFinder([a]); manager.checkPasteboard()
        copyLikeFinder([b]); manager.checkPasteboard()
        copyLikeFinder([a]); manager.checkPasteboard()
        XCTAssertEqual(manager.items.count, 2)
        XCTAssertEqual(manager.items[0].fileURLs, [a.absoluteString])
    }

    func testOnlyTheTenNewestItemsAreKept() {
        for i in 1...14 {
            copyText("item \(i)")
            manager.checkPasteboard()
        }
        XCTAssertEqual(manager.items.count, 10)
        XCTAssertEqual(manager.items.first?.text, "item 14")
        XCTAssertEqual(manager.items.last?.text, "item 5")
    }

    // MARK: - Pasting

    func testPastingAFileWritesARealFileBackToTheClipboard() throws {
        let url = try file("report.pdf")
        copyLikeFinder([url]); manager.checkPasteboard()
        copyText("something else")                       // the clipboard moves on
        manager.paste(manager.items[0], sendKeystroke: false)
        XCTAssertEqual(filesOnPasteboard().map(\.path), [url.path], "the receiving app must get the file, not a name")
    }

    func testPastingSeveralFilesWritesAllOfThem() throws {
        let urls = [try file("a.png"), try file("b.png"), try file("c.pdf")]
        copyLikeFinder(urls); manager.checkPasteboard()
        copyText("x")
        manager.paste(manager.items[0], sendKeystroke: false)
        XCTAssertEqual(filesOnPasteboard().map(\.path), urls.map(\.path))
    }

    func testFileNamesWithSpacesAndSpecialCharactersSurvivePasting() throws {
        let urls = [try file("my photo #1 (copy).png"), try file("ü ñ 日本.txt"), try file("100% done.md")]
        copyLikeFinder(urls); manager.checkPasteboard()
        copyText("x")
        manager.paste(manager.items[0], sendKeystroke: false)
        XCTAssertEqual(filesOnPasteboard().map(\.path), urls.map(\.path))
    }

    func testPastingTextWritesTheTextBack() {
        copyText("first"); manager.checkPasteboard()
        copyText("second")
        manager.paste(manager.items[0], sendKeystroke: false)
        XCTAssertEqual(pasteboard.string(forType: .string), "first")
    }

    func testPastingAnImageWritesAnImageBack() {
        let image = NSImage(size: NSSize(width: 8, height: 8), flipped: false) { rect in
            NSColor.blue.setFill(); rect.fill(); return true
        }
        pasteboard.clearContents(); pasteboard.writeObjects([image]); manager.checkPasteboard()
        copyText("x")
        manager.paste(manager.items[0], sendKeystroke: false)
        XCTAssertNotNil(NSImage(pasteboard: pasteboard))
    }

    func testOurOwnPasteIsNotRecordedAsANewCopy() throws {
        let url = try file("a.png")
        copyLikeFinder([url]); manager.checkPasteboard()
        copyText("later"); manager.checkPasteboard()
        let before = manager.items.count
        manager.paste(manager.items[1], sendKeystroke: false)
        manager.checkPasteboard()
        XCTAssertEqual(manager.items.count, before, "pasting must not add a duplicate entry")
    }

    func testPastingMovesTheItemToTheTop() {
        copyText("one"); manager.checkPasteboard()
        copyText("two"); manager.checkPasteboard()
        copyText("three"); manager.checkPasteboard()
        manager.paste(manager.items[2], sendKeystroke: false)
        XCTAssertEqual(manager.items.map(\.text), ["one", "three", "two"])
    }

    // MARK: - Private copies of files

    private var storedRoot: URL { folder.appendingPathComponent("Files") }

    private func fileWithText(_ name: String, in directory: URL? = nil, text: String = "hello") throws -> URL {
        let dir = directory ?? folder!
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try Data(text.utf8).write(to: url)
        return url
    }

    func testCopiedFilesGetAPrivateCopyAndPasteComesFromIt() async throws {
        let original = try fileWithText("report.txt", text: "quarterly numbers")
        copyLikeFinder([original]); manager.checkPasteboard()
        await manager.finishStoring()
        XCTAssertNotNil(manager.items[0].storedFolder)

        copyText("something else")
        manager.paste(manager.items[0], sendKeystroke: false)
        let pasted = try XCTUnwrap(filesOnPasteboard().first)
        XCTAssertTrue(pasted.path.hasPrefix(storedRoot.path), "pasted from the private copy: \(pasted.path)")
        XCTAssertEqual(pasted.lastPathComponent, "report.txt", "the name must be kept")
        XCTAssertEqual(try String(contentsOf: pasted, encoding: .utf8), "quarterly numbers")
    }

    func testPastingStillWorksAfterTheOriginalIsDeletedOrMoved() async throws {
        let original = try fileWithText("gone.txt", text: "still here")
        copyLikeFinder([original]); manager.checkPasteboard()
        await manager.finishStoring()
        try FileManager.default.removeItem(at: original)

        copyText("x")
        manager.paste(manager.items[0], sendKeystroke: false)
        let pasted = try XCTUnwrap(filesOnPasteboard().first)
        XCTAssertEqual(try String(contentsOf: pasted, encoding: .utf8), "still here")
    }

    func testBeforeTheCopyIsFinishedPastingUsesTheOriginal() throws {
        let original = try fileWithText("early.txt")
        copyLikeFinder([original]); manager.checkPasteboard()
        copyText("x")
        manager.paste(manager.items[0], sendKeystroke: false)   // no await: the copy may not be done yet
        XCTAssertEqual(filesOnPasteboard().map(\.lastPathComponent), ["early.txt"])
    }

    func testFilesOverTheSizeLimitAreNotCopiedAndPasteFromTheOriginal() async throws {
        manager.maxStoredBytes = 10
        let big = try fileWithText("big.bin", text: String(repeating: "x", count: 100))
        copyLikeFinder([big]); manager.checkPasteboard()
        await manager.finishStoring()
        XCTAssertNil(manager.items[0].storedFolder)
        XCTAssertFalse(FileManager.default.fileExists(atPath: storedRoot.path), "nothing should be left behind")

        copyText("x")
        manager.paste(manager.items[0], sendKeystroke: false)
        XCTAssertEqual(filesOnPasteboard().map(\.path), [big.path])
    }

    func testTheLimitCountsAllFilesOfOneCopyTogether() async throws {
        manager.maxStoredBytes = 150
        let a = try fileWithText("a.bin", text: String(repeating: "x", count: 100))
        let b = try fileWithText("b.bin", text: String(repeating: "x", count: 100))
        copyLikeFinder([a, b]); manager.checkPasteboard()
        await manager.finishStoring()
        XCTAssertNil(manager.items[0].storedFolder)
    }

    func testFoldersAreCopiedWithTheirContents() async throws {
        let dir = folder.appendingPathComponent("Project")
        _ = try fileWithText("notes.txt", in: dir, text: "inside")
        _ = try fileWithText("deep.txt", in: dir.appendingPathComponent("sub"), text: "deeper")
        copyLikeFinder([dir]); manager.checkPasteboard()
        await manager.finishStoring()

        copyText("x")
        manager.paste(manager.items[0], sendKeystroke: false)
        let pasted = try XCTUnwrap(filesOnPasteboard().first)
        XCTAssertEqual(pasted.lastPathComponent, "Project")
        XCTAssertEqual(try String(contentsOf: pasted.appendingPathComponent("notes.txt"), encoding: .utf8), "inside")
        XCTAssertEqual(try String(contentsOf: pasted.appendingPathComponent("sub/deep.txt"), encoding: .utf8), "deeper")
    }

    func testTwoFilesWithTheSameNameKeepTheirNames() async throws {
        let one = try fileWithText("photo.jpg", in: folder.appendingPathComponent("one"), text: "first")
        let two = try fileWithText("photo.jpg", in: folder.appendingPathComponent("two"), text: "second")
        copyLikeFinder([one, two]); manager.checkPasteboard()
        await manager.finishStoring()

        copyText("x")
        manager.paste(manager.items[0], sendKeystroke: false)
        let pasted = filesOnPasteboard()
        XCTAssertEqual(pasted.map(\.lastPathComponent), ["photo.jpg", "photo.jpg"])
        XCTAssertEqual(try pasted.map { try String(contentsOf: $0, encoding: .utf8) }, ["first", "second"])
    }

    func testRemovingAnItemDeletesItsCopies() async throws {
        let original = try fileWithText("a.txt")
        copyLikeFinder([original]); manager.checkPasteboard()
        await manager.finishStoring()
        let stored = storedRoot.appendingPathComponent(try XCTUnwrap(manager.items[0].storedFolder))
        XCTAssertTrue(FileManager.default.fileExists(atPath: stored.path))
        manager.remove(manager.items[0])
        XCTAssertFalse(FileManager.default.fileExists(atPath: stored.path))
    }

    func testClearingDeletesAllCopies() async throws {
        copyLikeFinder([try fileWithText("a.txt")]); manager.checkPasteboard()
        copyLikeFinder([try fileWithText("b.txt")]); manager.checkPasteboard()
        await manager.finishStoring()
        manager.clear()
        let left = (try? FileManager.default.contentsOfDirectory(atPath: storedRoot.path)) ?? []
        XCTAssertTrue(left.isEmpty, "\(left)")
    }

    func testCopiesOfItemsPushedOutOfTheHistoryAreDeleted() async throws {
        for i in 1...12 {
            copyLikeFinder([try fileWithText("f\(i).txt")]); manager.checkPasteboard()
            await manager.finishStoring()
        }
        XCTAssertEqual(manager.items.count, 10)
        let left = (try? FileManager.default.contentsOfDirectory(atPath: storedRoot.path)) ?? []
        XCTAssertEqual(left.count, 10, "only the ten kept items should have copies")
    }

    func testCopiesSurviveARestart() async throws {
        let original = try fileWithText("keep.txt", text: "kept")
        copyLikeFinder([original]); manager.checkPasteboard()
        await manager.finishStoring()
        try FileManager.default.removeItem(at: original)

        let again = ClipboardManager(pasteboard: pasteboard, directory: folder)
        copyText("x")
        again.paste(again.items[0], sendKeystroke: false)
        XCTAssertEqual(try String(contentsOf: try XCTUnwrap(filesOnPasteboard().first), encoding: .utf8), "kept")
    }

    func testFileStoreHelpers() throws {
        let file = try fileWithText("size.txt", text: "12345")
        XCTAssertEqual(ClipboardFileStore.size(of: file), 5)
        XCTAssertEqual(ClipboardFileStore.size(of: folder.appendingPathComponent("missing")), 0)

        let target = folder.appendingPathComponent("target")
        XCTAssertFalse(ClipboardFileStore.copy([file, folder.appendingPathComponent("missing")], into: target, maxBytes: 1_000),
                       "a missing file must fail the whole copy")
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path), "and leave nothing behind")
        XCTAssertFalse(ClipboardFileStore.copy([], into: target, maxBytes: 1_000))
    }

    // MARK: - History file

    func testHistoryIsRestoredByANewManager() throws {
        let url = try file("a.png")
        copyLikeFinder([url]); manager.checkPasteboard()
        copyText("note to self"); manager.checkPasteboard()
        let again = ClipboardManager(pasteboard: pasteboard, directory: folder)
        XCTAssertEqual(again.items.map(\.kind), [.text, .files])
        XCTAssertEqual(again.items[1].fileURLs, [url.absoluteString])
    }

    func testClearingRemovesEverything() throws {
        copyText("a"); manager.checkPasteboard()
        manager.clear()
        XCTAssertTrue(manager.items.isEmpty)
        XCTAssertTrue(ClipboardManager(pasteboard: pasteboard, directory: folder).items.isEmpty)
    }
}
