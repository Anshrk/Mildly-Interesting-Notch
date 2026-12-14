//
//  FloatingNoteTests.swift
//  boringNotchTests
//
//  The note model: titles, counts and reading time shown in lists and in the
//  notes footer.
//

import XCTest
@testable import Mildly_Interesting_Notch

final class FloatingNoteTests: XCTestCase {
    private func note(_ text: String) -> FloatingNote {
        FloatingNote(id: UUID(), text: text, modified: Date())
    }

    func testTitleIsTheFirstNonEmptyLine() {
        XCTAssertEqual(note("Shopping list\n- milk").title, "Shopping list")
        XCTAssertEqual(note("\n\n  \nSecond paragraph\nthird").title, "Second paragraph")
    }

    func testTitleDropsHeadingHashes() {
        XCTAssertEqual(note("# Big title").title, "Big title")
        XCTAssertEqual(note("###### Small title").title, "Small title")
        XCTAssertEqual(note("##Tight").title, "Tight")
    }

    func testEmptyOrHashOnlyNotesAreCalledNewNote() {
        XCTAssertEqual(note("").title, "New Note")
        XCTAssertEqual(note("   \n\n").title, "New Note")
        XCTAssertEqual(note("###").title, "New Note")
    }

    func testWordCountIgnoresExtraWhitespaceAndNewlines() {
        XCTAssertEqual(note("").wordCount, 0)
        XCTAssertEqual(note("one").wordCount, 1)
        XCTAssertEqual(note("  one   two\n\nthree\tfour  ").wordCount, 4)
    }

    func testCharacterCountCountsEmojiAsOneCharacter() {
        XCTAssertEqual(note("abc").characterCount, 3)
        XCTAssertEqual(note("a😀b").characterCount, 3)
    }

    func testReadingTimeRoundsUpAtTwoHundredWordsPerMinute() {
        let words = { (n: Int) in self.note(Array(repeating: "word", count: n).joined(separator: " ")) }
        XCTAssertEqual(words(0).readMinutes, 0)
        XCTAssertEqual(words(1).readMinutes, 1)
        XCTAssertEqual(words(200).readMinutes, 1)
        XCTAssertEqual(words(201).readMinutes, 2)
        XCTAssertEqual(words(410).readMinutes, 3)
    }

    func testNewNotesAreNeitherPinnedNorFavorite() {
        let n = note("x")
        XCTAssertFalse(n.pinned)
        XCTAssertFalse(n.favorite)
    }
}
