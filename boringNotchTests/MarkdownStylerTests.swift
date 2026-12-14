//
//  MarkdownStylerTests.swift
//  boringNotchTests
//
//  The notes editor styles Markdown live. The one rule that must never break
//  is that styling changes attributes only, never the characters, because the
//  file on disk is the text the user typed.
//

import AppKit
import XCTest
@testable import Mildly_Interesting_Notch

final class MarkdownStylerTests: XCTestCase {
    private let config = MarkdownStyler.Config(fontSize: 14, monospaced: false)

    private func styled(_ text: String) -> NSTextStorage {
        let storage = NSTextStorage(string: text)
        MarkdownStyler.apply(to: storage, config: config)
        return storage
    }

    private func font(in storage: NSTextStorage, at index: Int) -> NSFont? {
        storage.attribute(.font, at: index, effectiveRange: nil) as? NSFont
    }

    func testStylingNeverChangesTheText() {
        let samples = [
            "", "plain", "# Heading", "**bold** and *italic* and ~~gone~~",
            "`code` and [a link](https://example.com)", "> quote\n- [ ] task\n1. one\n2. two",
            "```swift\nlet x = 1\n```\n", "unclosed **bold", "emoji 😀 **bold** ✅",
        ]
        for text in samples {
            XCTAssertEqual(styled(text).string, text, "text changed for: \(text)")
        }
    }

    func testStylingTwiceGivesTheSameText() {
        let storage = styled("# Title\n**bold**")
        MarkdownStyler.apply(to: storage, config: config)
        XCTAssertEqual(storage.string, "# Title\n**bold**")
    }

    func testHeadingIsLargerThanBodyText() throws {
        let storage = styled("# Title\nbody")
        let heading = try XCTUnwrap(font(in: storage, at: 2))
        let body = try XCTUnwrap(font(in: storage, at: 9))
        XCTAssertGreaterThan(heading.pointSize, body.pointSize)
    }

    func testBoldTextGetsABoldFontAndPlainTextDoesNot() throws {
        let storage = styled("plain **bold** plain")
        let bold = try XCTUnwrap(font(in: storage, at: 8))
        let plain = try XCTUnwrap(font(in: storage, at: 1))
        XCTAssertTrue(bold.fontDescriptor.symbolicTraits.contains(.bold))
        XCTAssertFalse(plain.fontDescriptor.symbolicTraits.contains(.bold))
    }

    func testStrikethroughIsApplied() {
        let storage = styled("~~gone~~")
        let value = storage.attribute(.strikethroughStyle, at: 3, effectiveRange: nil) as? Int
        XCTAssertNotNil(value)
    }

    func testCodeInsideAFenceIsNotStyledAsMarkdown() throws {
        let storage = styled("```\n**not bold**\n```")
        let inside = try XCTUnwrap(font(in: storage, at: 6))
        XCTAssertFalse(inside.fontDescriptor.symbolicTraits.contains(.bold))
    }

    func testMonospacedSettingChangesTheBaseFont() {
        let mono = MarkdownStyler.baseFont(.init(fontSize: 14, monospaced: true))
        let prop = MarkdownStyler.baseFont(.init(fontSize: 14, monospaced: false))
        XCTAssertTrue(mono.isFixedPitch)
        XCTAssertFalse(prop.isFixedPitch)
    }
}
