//
//  SettingsDefaultsTests.swift
//  boringNotchTests
//
//  Pins the default value of settings that were chosen on purpose, so a later
//  edit cannot silently change them. These read each key's declared default,
//  not the stored value, so they do not depend on anyone's own settings.
//

import Defaults
import XCTest
@testable import Mildly_Interesting_Notch

final class SettingsDefaultsTests: XCTestCase {
    func testScreenshotsAreNeverCopiedOrSavedUnlessAsked() {
        XCTAssertFalse(Defaults.Keys.screenshotCopyToClipboard.defaultValue)
        XCTAssertFalse(Defaults.Keys.screenshotSaveToFile.defaultValue)
        XCTAssertEqual(Defaults.Keys.screenshotPresentation.defaultValue, "notch")
    }

    func testRecordingStartsWithSystemAudioOnAndMicrophoneOff() {
        XCTAssertTrue(Defaults.Keys.recordingSystemAudio.defaultValue)
        XCTAssertFalse(Defaults.Keys.recordingMicrophone.defaultValue)
        XCTAssertEqual(Defaults.Keys.recordingCountdown.defaultValue, 0)
    }

    func testWindowSnappingStartsWithNoGap() {
        XCTAssertEqual(Defaults.Keys.windowGap.defaultValue, 0)
    }

    func testNotesDefaults() {
        XCTAssertTrue(Defaults.Keys.floatingNotesEnabled.defaultValue)
        XCTAssertFalse(Defaults.Keys.floatingNotesTransparent.defaultValue, "solid black background by default")
        XCTAssertFalse(Defaults.Keys.floatingNotesAutoSize.defaultValue)
        XCTAssertEqual(Defaults.Keys.floatingNotesDefaultExtension.defaultValue, "md")
        XCTAssertEqual(Defaults.Keys.floatingNotesFontSize.defaultValue, 14)
    }
}
