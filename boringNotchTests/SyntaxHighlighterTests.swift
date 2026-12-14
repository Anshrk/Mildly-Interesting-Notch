//
//  SyntaxHighlighterTests.swift
//  boringNotchTests
//
//  The fenced-code highlighter colors one line at a time. These tests check
//  the precedence rules (comments beat strings and keywords) and that the
//  comment style follows the language.
//

import AppKit
import XCTest
@testable import Mildly_Interesting_Notch

final class SyntaxHighlighterTests: XCTestCase {
    private func highlighted(_ code: String, language: String) -> NSTextStorage {
        let storage = NSTextStorage(string: code)
        let text = storage.string as NSString
        SyntaxHighlighter.highlight(
            in: storage, line: NSRange(location: 0, length: text.length), text: text, language: language
        )
        return storage
    }

    private func color(_ storage: NSTextStorage, at index: Int) -> NSColor? {
        storage.attribute(.foregroundColor, at: index, effectiveRange: nil) as? NSColor
    }

    func testHighlightingNeverChangesTheText() {
        let code = #"let x = "hi" // note 42"#
        XCTAssertEqual(highlighted(code, language: "swift").string, code)
    }

    func testKeywordsNumbersAndStringsGetTheirColors() {
        let storage = highlighted(#"let n = 42 + "text""#, language: "swift")
        XCTAssertEqual(color(storage, at: 0), .systemPink, "keyword")
        XCTAssertEqual(color(storage, at: 8), .systemOrange, "number")
        XCTAssertEqual(color(storage, at: 14), .systemGreen, "string")
    }

    func testIdentifiersContainingKeywordsAreNotColored() {
        // "letter" contains "let" but is one word.
        let storage = highlighted("letter", language: "swift")
        XCTAssertNil(color(storage, at: 0))
    }

    func testSlashCommentWinsOverKeywordsAndStrings() {
        let storage = highlighted(#"// let x = "y""#, language: "swift")
        for i in [0, 3, 10] {
            XCTAssertEqual(color(storage, at: i), .systemGray, "index \(i)")
        }
    }

    func testPythonUsesHashComments() {
        let storage = highlighted("x = 1 # note", language: "python")
        XCTAssertEqual(color(storage, at: 8), .systemGray)
        XCTAssertEqual(color(storage, at: 4), .systemOrange, "code before the comment is still colored")
    }

    func testHashIsNotACommentInSwiftStyleLanguages() {
        let storage = highlighted("# not a comment", language: "swift")
        XCTAssertNotEqual(color(storage, at: 4), .systemGray)
    }

    func testSQLUsesDashComments() {
        let storage = highlighted("SELECT 1 -- all", language: "sql")
        XCTAssertEqual(color(storage, at: 12), .systemGray)
        XCTAssertEqual(color(storage, at: 0), .systemPink)
    }

    func testHighlightsOnlyTheGivenLineInAMultiLineDocument() {
        let storage = NSTextStorage(string: "plain line\nlet x = 1")
        let text = storage.string as NSString
        let second = text.lineRange(for: NSRange(location: 11, length: 0))
        SyntaxHighlighter.highlight(in: storage, line: second, text: text, language: "swift")
        XCTAssertNil(color(storage, at: 0), "first line untouched")
        XCTAssertEqual(color(storage, at: 11), .systemPink)
    }
}
