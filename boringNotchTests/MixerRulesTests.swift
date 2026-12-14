//
//  MixerRulesTests.swift
//  boringNotchTests
//
//  When the Volume tab shows the "allow System Audio Recording" warning, and
//  when a saved volume is applied again.
//

import XCTest
@testable import Mildly_Interesting_Notch

@MainActor
final class MixerRulesTests: XCTestCase {
    func testThePermissionWarningNeverShowsForAnAppThatIsNotPlaying() {
        XCTAssertFalse(MixerManager.showsUnavailable(failed: true, outputting: false))
        XCTAssertFalse(MixerManager.showsUnavailable(failed: false, outputting: false))
    }

    func testThePermissionWarningShowsWhenAPlayingAppCannotBeTapped() {
        XCTAssertTrue(MixerManager.showsUnavailable(failed: true, outputting: true))
        XCTAssertFalse(MixerManager.showsUnavailable(failed: false, outputting: true))
    }

    func testASavedVolumeIsAppliedWhenAnAppIsPlayingWithoutATap() {
        XCTAssertTrue(MixerManager.shouldReapply(gain: 0.5, outputting: true, hasSession: false, failed: false, wasOutputting: true))
    }

    func testNothingIsAppliedAt100PercentOrWhenNotPlayingOrAlreadyTapped() {
        XCTAssertFalse(MixerManager.shouldReapply(gain: 1, outputting: true, hasSession: false, failed: false, wasOutputting: true))
        XCTAssertFalse(MixerManager.shouldReapply(gain: 0.5, outputting: false, hasSession: false, failed: false, wasOutputting: false))
        XCTAssertFalse(MixerManager.shouldReapply(gain: 0.5, outputting: true, hasSession: true, failed: false, wasOutputting: true))
    }

    func testAFailedAppIsRetriedOnlyWhenItJustStartedPlaying() {
        XCTAssertTrue(MixerManager.shouldReapply(gain: 0.5, outputting: true, hasSession: false, failed: true, wasOutputting: false),
                      "it was idle when it failed, so try again now that it plays")
        XCTAssertFalse(MixerManager.shouldReapply(gain: 0.5, outputting: true, hasSession: false, failed: true, wasOutputting: true),
                       "already playing and failed: do not retry every refresh")
    }
}
