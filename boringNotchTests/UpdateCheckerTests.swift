//
//  UpdateCheckerTests.swift
//  boringNotchTests
//
//  The update check's rules: which versions count as newer, and which answers from the
//  network are accepted. No network is used.
//

import Defaults
import XCTest
@testable import Mildly_Interesting_Notch

@MainActor
final class UpdateCheckerTests: XCTestCase {
    private func newer(_ remote: String, _ local: String) -> Bool { UpdateChecker.isNewer(remote, than: local) }

    func testHigherVersionsAreNewer() {
        XCTAssertTrue(newer("0.2.1", "0.2.0"))
        XCTAssertTrue(newer("0.3.0", "0.2.9"))
        XCTAssertTrue(newer("1.0.0", "0.9.9"))
        XCTAssertTrue(newer("0.10.0", "0.9.0"), "compared as numbers, not text")
    }

    func testSameOrLowerVersionsAreNotNewer() {
        XCTAssertFalse(newer("0.2.0", "0.2.0"))
        XCTAssertFalse(newer("0.1.9", "0.2.0"))
        XCTAssertFalse(newer("0.9.0", "0.10.0"))
    }

    func testAVPrefixAndMissingPartsAreHandled() {
        XCTAssertTrue(newer("v0.3.0", "0.2.0"))
        XCTAssertFalse(newer("v0.2", "0.2.0"), "0.2 is the same as 0.2.0")
        XCTAssertTrue(newer("0.2.0.1", "0.2.0"))
    }

    func testAnythingThatIsNotPlainNumbersIsNeverNewer() {
        for bad in ["", "latest", "1.0.0-beta", "1.x", "1..0", "abc", "9999999.0", "١.٠", "1.2.3.4.5"] {
            XCTAssertFalse(newer(bad, "0.2.0"), "\(bad)")
        }
    }

    private func json(tag: String, url: String) -> Data {
        Data(#"{"tag_name":"\#(tag)","html_url":"\#(url)","name":"x"}"#.utf8)
    }

    func testAGoodAnswerIsParsed() throws {
        let release = try XCTUnwrap(UpdateChecker.parseRelease(
            json(tag: "v0.3.0", url: "https://github.com/Anshrk/Mildly-Interesting-Notch/releases/tag/v0.3.0")
        ))
        XCTAssertEqual(release.version, "0.3.0")
        XCTAssertEqual(release.url.absoluteString, "https://github.com/Anshrk/Mildly-Interesting-Notch/releases/tag/v0.3.0")
    }

    func testLinksToOtherPlacesAreRejected() {
        for url in [
            "https://evil.example.com/Anshrk/Mildly-Interesting-Notch/releases/tag/v9",
            "http://github.com/Anshrk/Mildly-Interesting-Notch/releases/tag/v9",
            "https://github.com/SomeoneElse/Other/releases/tag/v9",
            "https://github.com.evil.example/Anshrk/Mildly-Interesting-Notch/x",
            "file:///etc/passwd", "javascript:alert(1)", "",
        ] {
            XCTAssertNil(UpdateChecker.parseRelease(json(tag: "v9.0.0", url: url)), url)
        }
    }

    func testBrokenOrUnexpectedAnswersAreRejected() {
        XCTAssertNil(UpdateChecker.parseRelease(Data()))
        XCTAssertNil(UpdateChecker.parseRelease(Data("not json".utf8)))
        XCTAssertNil(UpdateChecker.parseRelease(Data(#"{"message":"Not Found"}"#.utf8)))
        XCTAssertNil(UpdateChecker.parseRelease(json(tag: "release-candidate", url: "https://github.com/Anshrk/Mildly-Interesting-Notch/x")))
    }

    func testTheCheckIsOffByDefault() {
        XCTAssertFalse(Defaults.Keys.updateCheckEnabled.defaultValue)
    }
}
