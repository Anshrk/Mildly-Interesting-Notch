//
//  RecordingAudioTests.swift
//  boringNotchTests
//
//  The recording engine's audio rules, using synthetic audio buffers so no
//  permission, display or microphone is needed. These are the rules that fixed
//  the "writer failed" recordings: buffers must follow each other exactly, and
//  a muted microphone must be written as silence, not left as a gap.
//

import AVFoundation
import CoreMedia
import ScreenCaptureKit
import XCTest
@testable import Mildly_Interesting_Notch

@MainActor
final class RecordingAudioTests: XCTestCase {
    private let sampleRate = 48_000.0

    /// A mono 32-bit float audio buffer of `frames` frames starting at `start` seconds.
    private func audioBuffer(start: Double, frames: Int = 4_800, value: Float = 0.5) throws -> CMSampleBuffer {
        var asbd = AudioStreamBasicDescription(
            mSampleRate: sampleRate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4,
            mChannelsPerFrame: 1, mBitsPerChannel: 32, mReserved: 0
        )
        var format: CMAudioFormatDescription?
        XCTAssertEqual(CMAudioFormatDescriptionCreate(
            allocator: kCFAllocatorDefault, asbd: &asbd, layoutSize: 0, layout: nil,
            magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format
        ), noErr)

        let samples = [Float](repeating: value, count: frames)
        let byteCount = frames * 4
        var block: CMBlockBuffer?
        XCTAssertEqual(CMBlockBufferCreateWithMemoryBlock(
            allocator: kCFAllocatorDefault, memoryBlock: nil, blockLength: byteCount,
            blockAllocator: kCFAllocatorDefault, customBlockSource: nil, offsetToData: 0,
            dataLength: byteCount, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &block
        ), noErr)
        samples.withUnsafeBytes {
            XCTAssertEqual(CMBlockBufferReplaceDataBytes(
                with: $0.baseAddress!, blockBuffer: block!, offsetIntoDestination: 0, dataLength: byteCount
            ), noErr)
        }

        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: Int32(sampleRate)),
            presentationTimeStamp: CMTime(seconds: start, preferredTimescale: Int32(sampleRate)),
            decodeTimeStamp: .invalid
        )
        var buffer: CMSampleBuffer?
        XCTAssertEqual(CMSampleBufferCreate(
            allocator: kCFAllocatorDefault, dataBuffer: block, dataReady: true,
            makeDataReadyCallback: nil, refcon: nil, formatDescription: format,
            sampleCount: frames, sampleTimingEntryCount: 1, sampleTimingArray: &timing,
            sampleSizeEntryCount: 0, sampleSizeArray: nil, sampleBufferOut: &buffer
        ), noErr)
        return try XCTUnwrap(buffer)
    }

    private func start(of buffer: CMSampleBuffer) -> Double { CMSampleBufferGetPresentationTimeStamp(buffer).seconds }
    private func end(of buffer: CMSampleBuffer) -> Double { (CMSampleBufferGetPresentationTimeStamp(buffer) + CMSampleBufferGetDuration(buffer)).seconds }

    private func floats(in buffer: CMSampleBuffer) throws -> [Float] {
        let block = try XCTUnwrap(CMSampleBufferGetDataBuffer(buffer))
        let length = CMBlockBufferGetDataLength(block)
        var out = [Float](repeating: 99, count: length / 4)
        XCTAssertEqual(out.withUnsafeMutableBytes {
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: $0.baseAddress!)
        }, noErr)
        return out
    }

    // MARK: - continuousAudio

    func testTheFirstBufferPassesThroughAndSetsWhereTheNextShouldStart() throws {
        let engine = RecordingEngine()
        var next = CMTime.invalid
        let first = try audioBuffer(start: 10)
        let result = engine.continuousAudio(first, next: &next, label: "test")
        XCTAssertNotNil(result)
        XCTAssertEqual(next.seconds, end(of: first), accuracy: 1e-6)
    }

    func testAnExactlyFollowingBufferIsUntouched() throws {
        let engine = RecordingEngine()
        var next = CMTime.invalid
        let first = try audioBuffer(start: 10)
        _ = engine.continuousAudio(first, next: &next, label: "test")
        let second = try audioBuffer(start: end(of: first))
        let result = try XCTUnwrap(engine.continuousAudio(second, next: &next, label: "test"))
        XCTAssertEqual(start(of: result), start(of: second), accuracy: 1e-6)
        XCTAssertEqual(next.seconds, end(of: second), accuracy: 1e-6)
    }

    func testSmallTimestampJitterIsMovedToTheExactPlace() throws {
        let engine = RecordingEngine()
        for jitter in [0.01, -0.01, 0.029, -0.029] {
            var next = CMTime.invalid
            let first = try audioBuffer(start: 10)
            _ = engine.continuousAudio(first, next: &next, label: "test")
            let expected = end(of: first)
            let late = try audioBuffer(start: expected + jitter)
            let result = try XCTUnwrap(engine.continuousAudio(late, next: &next, label: "test"), "jitter \(jitter)")
            XCTAssertEqual(start(of: result), expected, accuracy: 1e-5, "jitter \(jitter) should snap back")
            XCTAssertEqual(next.seconds, expected + 0.1, accuracy: 1e-5)
        }
    }

    func testMovingABufferKeepsItsLength() throws {
        let engine = RecordingEngine()
        var next = CMTime.invalid
        let first = try audioBuffer(start: 10)
        _ = engine.continuousAudio(first, next: &next, label: "test")
        let jittered = try audioBuffer(start: end(of: first) + 0.01)
        let originalLength = CMSampleBufferGetDuration(jittered).seconds
        let result = try XCTUnwrap(engine.continuousAudio(jittered, next: &next, label: "test"))
        XCTAssertEqual(CMSampleBufferGetDuration(result).seconds, originalLength, accuracy: 1e-6,
                       "moving a buffer must not change how long it lasts")
        XCTAssertEqual(CMSampleBufferGetNumSamples(result), CMSampleBufferGetNumSamples(jittered))
    }

    func testAnOverlapTooBigToBeJitterIsDropped() throws {
        let engine = RecordingEngine()
        var next = CMTime.invalid
        let first = try audioBuffer(start: 10)
        _ = engine.continuousAudio(first, next: &next, label: "test")
        let before = next
        let overlapping = try audioBuffer(start: end(of: first) - 0.05)
        XCTAssertNil(engine.continuousAudio(overlapping, next: &next, label: "test"))
        XCTAssertEqual(next, before, "a dropped buffer must not move the expected time")
    }

    func testARealGapIsKeptAndTheExpectedTimeFollowsIt() throws {
        let engine = RecordingEngine()
        var next = CMTime.invalid
        let first = try audioBuffer(start: 10)
        _ = engine.continuousAudio(first, next: &next, label: "test")
        let after = try audioBuffer(start: end(of: first) + 0.5)
        let result = try XCTUnwrap(engine.continuousAudio(after, next: &next, label: "test"))
        XCTAssertEqual(start(of: result), start(of: after), accuracy: 1e-6, "not moved")
        XCTAssertEqual(next.seconds, end(of: after), accuracy: 1e-6)
    }

    func testLongStreamsStayContinuousDespiteJitter() throws {
        let engine = RecordingEngine()
        var next = CMTime.invalid
        var cursor = 5.0
        var previousEnd: Double?
        for i in 0..<200 {
            let jitter = (i % 2 == 0 ? 0.004 : -0.004)
            let buffer = try audioBuffer(start: cursor + (i == 0 ? 0 : jitter))
            let result = try XCTUnwrap(engine.continuousAudio(buffer, next: &next, label: "test"), "buffer \(i)")
            if let previousEnd {
                XCTAssertEqual(start(of: result), previousEnd, accuracy: 1e-5, "buffer \(i) must start where the last ended")
            }
            previousEnd = end(of: result)
            cursor += 0.1
        }
    }

    // MARK: - silence

    func testSilenceZeroesTheSamplesButKeepsLengthAndTiming() throws {
        let buffer = try audioBuffer(start: 3, frames: 960, value: 0.7)
        XCTAssertTrue(try floats(in: buffer).allSatisfy { $0 == 0.7 })
        RecordingEngine.silence(buffer)
        let after = try floats(in: buffer)
        XCTAssertEqual(after.count, 960)
        XCTAssertTrue(after.allSatisfy { $0 == 0 })
        XCTAssertEqual(CMSampleBufferGetNumSamples(buffer), 960)
        XCTAssertEqual(start(of: buffer), 3, accuracy: 1e-6)
    }

    func testSilencedBuffersStillFitTheContinuityRule() throws {
        // The muted microphone is written as silence, so it must not create a gap.
        let engine = RecordingEngine()
        var next = CMTime.invalid
        let first = try audioBuffer(start: 1)
        _ = engine.continuousAudio(first, next: &next, label: "mic")
        let muted = try audioBuffer(start: end(of: first), value: 0.9)
        RecordingEngine.silence(muted)
        let result = try XCTUnwrap(engine.continuousAudio(muted, next: &next, label: "mic"))
        XCTAssertEqual(start(of: result), end(of: first), accuracy: 1e-6)
    }

    // MARK: - isCompleteFrame

    func testABufferWithoutFrameInfoIsNotACompleteFrame() throws {
        XCTAssertFalse(RecordingEngine.isCompleteFrame(try audioBuffer(start: 0)))
    }

    func testOnlyCompleteFramesAreAccepted() throws {
        for (status, expected) in [(SCFrameStatus.complete, true), (.idle, false), (.blank, false), (.suspended, false)] {
            let buffer = try audioBuffer(start: 0)
            let attachments = try XCTUnwrap(CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: true))
            let dictionary = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(
                dictionary,
                Unmanaged.passUnretained(SCStreamFrameInfo.status.rawValue as CFString).toOpaque(),
                Unmanaged.passUnretained(NSNumber(value: status.rawValue)).toOpaque()
            )
            XCTAssertEqual(RecordingEngine.isCompleteFrame(buffer), expected, "\(status)")
        }
    }

    // MARK: - Sizes

    func testEncoderSizesAreEvenAndAtLeastTwo() {
        let even = ScreenRecordingManager.evenDimension
        XCTAssertEqual(even(0), 2)
        XCTAssertEqual(even(-50), 2)
        XCTAssertEqual(even(1), 2)
        XCTAssertEqual(even(3), 2)
        XCTAssertEqual(even(4), 4)
        XCTAssertEqual(even(1439.6), 1440)
        XCTAssertEqual(even(1439.4), 1438)
        XCTAssertEqual(even(2879), 2878)
        for v in stride(from: CGFloat(2), through: 4000, by: 7.3) {
            XCTAssertEqual(even(v) % 2, 0, "\(v)")
        }
    }
}
