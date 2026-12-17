//
//  RecordingEngine.swift
//  boringNotch
//
//  Records the screen to an MP4 with ScreenCaptureKit and AVAssetWriter: video,
//  optional system audio, optional microphone (macOS 15+, as its own track).
//
//  The file is written as a fragmented movie (a few seconds per fragment), so if
//  the app is force-quit or crashes mid-recording, everything up to the last
//  fragment still plays. A normal stop or quit finishes the file properly.
//

import AVFoundation
import ScreenCaptureKit
import os

private let recordingLog = Logger(subsystem: "mildlyinteresting.notch", category: "recording")

final class RecordingEngine: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    struct Config {
        var filter: SCContentFilter
        var width: Int
        var height: Int
        /// In points, relative to the display's top-left. Nil records everything the filter shows.
        var sourceRect: CGRect?
        var fps: Int
        var showsCursor: Bool
        var systemAudio: Bool
        /// Whether a microphone track exists. It can then be switched on and off while recording.
        var microphoneTrack: Bool
        var microphoneOn: Bool
        var outputURL: URL
    }

    /// Called if the stream ends by itself (for example "Stop Sharing" in the menu bar). The file is already finished.
    var onUnexpectedStop: ((URL?) -> Void)?

    private let queue = DispatchQueue(label: "recording.engine")
    private var stream: SCStream?
    private var streamConfiguration: SCStreamConfiguration?
    private var writer: AVAssetWriter?
    private var videoInput: AVAssetWriterInput?
    private var systemAudioInput: AVAssetWriterInput?
    private var microphoneInput: AVAssetWriterInput?
    private var microphoneOn = false
    /// True once the stream is delivering microphone samples.
    private var microphoneCapturing = false
    /// True if the file could not be finished properly but was kept.
    private(set) var finishedWithProblem = false
    private var sessionStarted = false
    private var startTime = CMTime.invalid
    private var lastVideoTime = CMTime.invalid
    private var finishing = false
    private var writerFailed = false
    private var loggedMicrophoneFormat = false
    private var lastSystemAudioTime = CMTime.invalid
    private var lastMicrophoneTime = CMTime.invalid
    /// Where the next audio buffer should start if the audio is continuous.
    private var nextSystemAudioTime = CMTime.invalid
    private var nextMicrophoneTime = CMTime.invalid
    private var audioFixed = 0, audioOverlapDropped = 0, audioGaps = 0, videoBackwards = 0
    private var anomalyLog: [String] = []
    private var droppedSamples = 0
    private var expectedWidth = 0
    private var expectedHeight = 0
    private var lastFrameStatus: Int?
    private var loggedSizeMismatch = false
    private var heartbeat: DispatchSourceTimer?
    private var stats = Stats()

    /// What happened to incoming samples since the last heartbeat, to see where a recording stalls.
    private struct Stats {
        var videoSeen = 0, videoAppended = 0, videoNotReady = 0, videoNotComplete = 0
        var systemAudioSeen = 0, systemAudioAppended = 0
        var micSeen = 0, micAppended = 0
    }
    private(set) var outputURL: URL?

    // MARK: - Starting

    func start(_ config: Config) async throws {
        outputURL = config.outputURL
        expectedWidth = config.width
        expectedHeight = config.height

        // The writer.
        let writer = try AVAssetWriter(outputURL: config.outputURL, fileType: .mp4)
        writer.movieFragmentInterval = CMTime(seconds: 4, preferredTimescale: 600)

        let bitrate = max(2_000_000, Int(Double(config.width * config.height * config.fps) * 0.07))
        let video = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: config.width,
            AVVideoHeightKey: config.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: bitrate,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
                AVVideoExpectedSourceFrameRateKey: config.fps,
                AVVideoMaxKeyFrameIntervalKey: config.fps * 2,
            ],
        ])
        video.expectsMediaDataInRealTime = true
        writer.add(video)

        var system: AVAssetWriterInput?
        if config.systemAudio {
            system = Self.audioInput(channels: 2, bitrate: 160_000)
            writer.add(system!)
        }
        var microphone: AVAssetWriterInput?
        if config.microphoneTrack {
            microphone = Self.audioInput(channels: 1, bitrate: 96_000)
            writer.add(microphone!)
        }
        guard writer.startWriting() else {
            throw writer.error ?? RecordingError.writerFailed
        }

        queue.sync {
            self.writer = writer
            self.videoInput = video
            self.systemAudioInput = system
            self.microphoneInput = microphone
            self.microphoneOn = config.microphoneOn
            self.sessionStarted = false
            self.finishing = false
        }

        // The stream.
        let configuration = SCStreamConfiguration()
        configuration.width = config.width
        configuration.height = config.height
        if let rect = config.sourceRect { configuration.sourceRect = rect }
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: CMTimeScale(config.fps))
        configuration.queueDepth = 6
        configuration.pixelFormat = kCVPixelFormatType_32BGRA
        configuration.showsCursor = config.showsCursor
        configuration.capturesAudio = config.systemAudio
        configuration.sampleRate = 48000
        configuration.channelCount = 2
        configuration.excludesCurrentProcessAudio = true
        if #available(macOS 15.0, *) {
            configuration.captureMicrophone = config.microphoneTrack && config.microphoneOn
        }
        microphoneCapturing = config.microphoneTrack && config.microphoneOn

        let stream = SCStream(filter: config.filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        if config.systemAudio {
            try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        }
        if #available(macOS 15.0, *), config.microphoneTrack {
            try stream.addStreamOutput(self, type: .microphone, sampleHandlerQueue: queue)
        }
        self.stream = stream
        self.streamConfiguration = configuration

        do {
            try await stream.startCapture()
        } catch {
            self.stream = nil
            queue.sync { writer.cancelWriting() }
            try? FileManager.default.removeItem(at: config.outputURL)
            throw error
        }
        startHeartbeat()
        recordingLog.notice("recording started: \(config.width)x\(config.height) at \(config.fps) fps, system audio \(config.systemAudio, privacy: .public), mic track \(config.microphoneTrack, privacy: .public)")
    }

    private static func audioInput(channels: Int, bitrate: Int) -> AVAssetWriterInput {
        let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: 48000,
            AVNumberOfChannelsKey: channels,
            AVEncoderBitRateKey: bitrate,
        ])
        input.expectsMediaDataInRealTime = true
        return input
    }

    // MARK: - Microphone

    /// Turns the microphone on or off while recording. Throws if macOS refuses the change.
    ///
    /// Turning it off does not stop the microphone stream: the track keeps being written, as silence.
    /// A gap in the middle of the track stops the file writer from finishing the file.
    func setMicrophone(_ on: Bool) async throws {
        guard #available(macOS 15.0, *), let stream, let configuration = streamConfiguration else {
            throw RecordingError.microphoneUnavailable
        }
        guard queue.sync(execute: { microphoneInput != nil }) else { throw RecordingError.noMicrophoneTrack }
        // The first time the microphone is wanted, the stream has to start capturing it.
        if on, !queue.sync(execute: { microphoneCapturing }) {
            configuration.captureMicrophone = true
            try await stream.updateConfiguration(configuration)
            queue.sync { microphoneCapturing = true }
        }
        queue.sync { microphoneOn = on }
    }

    // MARK: - Samples

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard sampleBuffer.isValid, let writer, !finishing, !writerFailed else { return }
        guard writer.status == .writing else {
            if writer.status == .failed { handleWriterFailure(writer) }
            return
        }
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer)
        // A sample without a usable timestamp would make the writer fail, so it is skipped.
        guard time.isValid, time.isNumeric else {
            droppedSamples += 1
            return
        }

        switch type {
        case .screen:
            stats.videoSeen += 1
            logFrameDiagnostics(sampleBuffer)
            guard Self.isCompleteFrame(sampleBuffer), let videoInput else {
                stats.videoNotComplete += 1
                return
            }
            if !sessionStarted {
                writer.startSession(atSourceTime: time)
                sessionStarted = true
                startTime = time
            }
            if lastVideoTime.isValid, time <= lastVideoTime {
                videoBackwards += 1
                note("video frame went back in time: \(time.seconds) <= \(lastVideoTime.seconds)")
                return
            }
            if videoInput.isReadyForMoreMediaData {
                videoInput.append(sampleBuffer)
                lastVideoTime = time
                stats.videoAppended += 1
            } else {
                stats.videoNotReady += 1
            }
        case .audio:
            stats.systemAudioSeen += 1
            guard sessionStarted, time >= startTime, let input = systemAudioInput, input.isReadyForMoreMediaData else { return }
            // Each track must move forward in time; out-of-order samples are dropped.
            guard let fixed = continuousAudio(sampleBuffer, next: &nextSystemAudioTime, label: "system audio") else {
                droppedSamples += 1
                return
            }
            input.append(fixed)
            lastSystemAudioTime = time
            stats.systemAudioAppended += 1
        default:
            // The microphone (macOS 15+).
            stats.micSeen += 1
            guard sessionStarted, time >= startTime,
                  let input = microphoneInput, input.isReadyForMoreMediaData else { return }
            guard let fixed = continuousAudio(sampleBuffer, next: &nextMicrophoneTime, label: "microphone") else {
                droppedSamples += 1
                return
            }
            if !loggedMicrophoneFormat {
                loggedMicrophoneFormat = true
                if let format = CMSampleBufferGetFormatDescription(sampleBuffer),
                   let description = CMAudioFormatDescriptionGetStreamBasicDescription(format)?.pointee {
                    recordingLog.notice("microphone samples: \(description.mChannelsPerFrame, privacy: .public) channel(s) at \(description.mSampleRate, privacy: .public) Hz")
                }
            }
            // Muted: still write the samples, but silent, so the track never has a hole in it.
            if !microphoneOn { Self.silence(fixed) }
            input.append(fixed)
            lastMicrophoneTime = time
            if microphoneOn { stats.micAppended += 1 }
        }

        if writer.status == .failed { handleWriterFailure(writer) }
    }

    /// Where the file ends: the latest thing written. A static screen sends no new video frames, so the last
    /// video frame alone would cut off the audio that kept coming after it.
    static func sessionEnd(start: CMTime, video: CMTime, systemAudio: CMTime, microphone: CMTime) -> CMTime {
        var end = start
        for time in [video, systemAudio, microphone] where time.isValid && time > end { end = time }
        return end
    }

    /// The file writer stopped working. Stop recording now, instead of recording on into a dead file,
    /// and keep what was already written.
    private func handleWriterFailure(_ writer: AVAssetWriter) {
        guard !writerFailed else { return }
        writerFailed = true
        let error = writer.error as NSError?
        let underlying = (error?.userInfo[NSUnderlyingErrorKey] as? NSError)
        recordingLog.error("""
            writer failed: \(error?.domain ?? "?", privacy: .public) \(error?.code ?? 0, privacy: .public) \
            \(error?.localizedDescription ?? "unknown", privacy: .public); underlying \
            \(underlying?.domain ?? "none", privacy: .public) \(underlying?.code ?? 0, privacy: .public); \
            dropped \(self.droppedSamples, privacy: .public) samples; recorded to \(self.lastVideoTime.seconds - self.startTime.seconds, privacy: .public) s; \
            audio retimed \(self.audioFixed, privacy: .public), overlaps dropped \(self.audioOverlapDropped, privacy: .public), gaps \(self.audioGaps, privacy: .public), \
            video went back \(self.videoBackwards, privacy: .public); mic on \(self.microphoneOn, privacy: .public)
            """)
        for line in anomalyLog { recordingLog.error("anomaly before failure: \(line, privacy: .public)") }
        Task {
            if let stream = self.stream {
                self.stream = nil
                try? await stream.stopCapture()
            }
            let url = await finishFile()
            onUnexpectedStop?(url)
        }
    }

    private func startHeartbeat() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 5, repeating: 5)
        timer.setEventHandler { [weak self] in
            guard let self, let writer = self.writer else { return }
            let s = self.stats
            self.stats = Stats()
            let recorded = self.lastVideoTime.isValid && self.startTime.isValid ? self.lastVideoTime.seconds - self.startTime.seconds : 0
            recordingLog.notice("""
                heartbeat: writer \(writer.status.rawValue, privacy: .public); recorded \(recorded, privacy: .public) s; \
                video seen \(s.videoSeen, privacy: .public) appended \(s.videoAppended, privacy: .public) \
                not-ready \(s.videoNotReady, privacy: .public) not-complete \(s.videoNotComplete, privacy: .public); \
                system audio \(s.systemAudioAppended, privacy: .public)/\(s.systemAudioSeen, privacy: .public); \
                mic \(s.micAppended, privacy: .public)/\(s.micSeen, privacy: .public); \
                timing: retimed \(self.audioFixed, privacy: .public) overlaps \(self.audioOverlapDropped, privacy: .public) \
                gaps \(self.audioGaps, privacy: .public) video-back \(self.videoBackwards, privacy: .public)
                """)
        }
        timer.resume()
        heartbeat = timer
    }

    /// Logs anything unusual about the incoming frames: a status other than "complete" the first time it
    /// appears or changes, and any frame whose size differs from the file's. This is to find out why a
    /// recording's writer can fail, for example while a screenshot overlay is on screen.
    private func logFrameDiagnostics(_ sampleBuffer: CMSampleBuffer) {
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
            as? [[SCStreamFrameInfo: Any]],
           let status = attachments.first?[.status] as? Int, status != lastFrameStatus {
            lastFrameStatus = status
            let name = SCFrameStatus(rawValue: status).map { String(describing: $0) } ?? "unknown"
            recordingLog.notice("frame status is now \(status, privacy: .public) (\(name, privacy: .public))")
        }
        if !loggedSizeMismatch, let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
            let width = CVPixelBufferGetWidth(buffer)
            let height = CVPixelBufferGetHeight(buffer)
            if width != expectedWidth || height != expectedHeight {
                loggedSizeMismatch = true
                recordingLog.error("frame size \(width, privacy: .public)x\(height, privacy: .public) differs from the file's \(self.expectedWidth, privacy: .public)x\(self.expectedHeight, privacy: .public)")
            }
        }
    }

    /// Remembers something unusual so it can be shown if the writer fails.
    private func note(_ text: String) {
        anomalyLog.append(text)
        if anomalyLog.count > 30 { anomalyLog.removeFirst() }
        if anomalyLog.count <= 6 { recordingLog.notice("anomaly: \(text, privacy: .public)") }
    }

    /// Audio buffers should follow each other exactly. If one starts a little early or late (timestamp
    /// jitter), it is moved to the exact place; an overlap that is too big to be jitter is dropped.
    func continuousAudio(_ buffer: CMSampleBuffer, next: inout CMTime, label: String) -> CMSampleBuffer? {
        let start = CMSampleBufferGetPresentationTimeStamp(buffer)
        let duration = CMSampleBufferGetDuration(buffer)
        guard duration.isValid, duration.isNumeric else { return buffer }

        guard next.isValid else {
            next = start + duration
            return buffer
        }
        let delta = (start - next).seconds  // negative: overlaps the previous buffer
        if abs(delta) < 0.03 {
            var retimed: CMSampleBuffer?
            if abs(delta) > 0.0001, let timing = Self.shiftedTiming(of: buffer, to: next),
               CMSampleBufferCreateCopyWithNewTiming(
                   allocator: kCFAllocatorDefault, sampleBuffer: buffer,
                   sampleTimingEntryCount: timing.count, sampleTimingArray: timing, sampleBufferOut: &retimed
               ) == noErr, let retimed {
                audioFixed += 1
                next = next + duration
                return retimed
            }
            next = next + duration
            return buffer
        }
        if delta < 0 {
            audioOverlapDropped += 1
            note("\(label) buffer overlaps the previous one by \(-delta) s, dropped")
            return nil
        }
        audioGaps += 1
        note("\(label) gap of \(delta) s")
        next = start + duration
        return buffer
    }

    /// The buffer's own timing entries, moved so the first one starts at `start`. Each entry's duration
    /// is the length of one sample (not the whole buffer), so it is kept as it is.
    static func shiftedTiming(of buffer: CMSampleBuffer, to start: CMTime) -> [CMSampleTimingInfo]? {
        var count = 0
        guard CMSampleBufferGetSampleTimingInfoArray(buffer, entryCount: 0, arrayToFill: nil, entriesNeededOut: &count) == noErr,
              count > 0
        else { return nil }
        var timing = [CMSampleTimingInfo](repeating: CMSampleTimingInfo(), count: count)
        guard CMSampleBufferGetSampleTimingInfoArray(buffer, entryCount: count, arrayToFill: &timing, entriesNeededOut: &count) == noErr
        else { return nil }
        let shift = start - timing[0].presentationTimeStamp
        for i in timing.indices {
            timing[i].presentationTimeStamp = timing[i].presentationTimeStamp + shift
            if timing[i].decodeTimeStamp.isValid { timing[i].decodeTimeStamp = timing[i].decodeTimeStamp + shift }
        }
        return timing
    }

    /// Overwrites the audio in a sample buffer with zeros (digital silence), keeping its length and timing.
    static func silence(_ sampleBuffer: CMSampleBuffer) {
        guard let block = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }
        let length = CMBlockBufferGetDataLength(block)
        guard length > 0 else { return }
        let zeros = [UInt8](repeating: 0, count: length)
        let status = zeros.withUnsafeBytes {
            CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: block, offsetIntoDestination: 0, dataLength: length)
        }
        if status != kCMBlockBufferNoErr {
            recordingLog.error("could not silence a microphone buffer, status \(status, privacy: .public)")
        }
    }

    /// Only frames with new content are written; ScreenCaptureKit also reports idle and blank frames.
    static func isCompleteFrame(_ sampleBuffer: CMSampleBuffer) -> Bool {
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int,
              SCFrameStatus(rawValue: raw) == .complete
        else { return false }
        return true
    }

    // MARK: - Stopping

    /// Stops recording and finishes the file. Returns its URL, or nil if nothing was recorded.
    func stop() async -> URL? {
        recordingLog.notice("stop requested")
        if let stream {
            self.stream = nil
            try? await stream.stopCapture()
            recordingLog.notice("stream stopped")
        }
        let url = await finishFile()
        recordingLog.notice("file finished: \(url?.lastPathComponent ?? "nothing saved", privacy: .public)")
        return url
    }

    /// For quitting the app: blocks briefly so the file is finished before the process ends.
    func stopSynchronously(timeout: TimeInterval) {
        let done = DispatchSemaphore(value: 0)
        Task.detached { [self] in
            _ = await stop()
            done.signal()
        }
        _ = done.wait(timeout: .now() + timeout)
    }

    private func finishFile() async -> URL? {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                guard !finishing, let writer else {
                    continuation.resume(returning: nil)
                    return
                }
                finishing = true
                heartbeat?.cancel()
                heartbeat = nil
                let url = outputURL

                // The writer failed after recording started: keep the fragments already written.
                if writer.status == .failed, sessionStarted, let url,
                   let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? Int, size > 0 {
                    recordingLog.notice("keeping a partial recording (\(size, privacy: .public) bytes)")
                    self.writer = nil
                    continuation.resume(returning: url)
                    return
                }

                // No frame ever arrived: there is nothing worth keeping.
                guard writer.status == .writing, sessionStarted else {
                    writer.cancelWriting()
                    if let url { try? FileManager.default.removeItem(at: url) }
                    self.writer = nil
                    continuation.resume(returning: nil)
                    return
                }
                videoInput?.markAsFinished()
                systemAudioInput?.markAsFinished()
                microphoneInput?.markAsFinished()
                writer.endSession(atSourceTime: Self.sessionEnd(
                    start: startTime, video: lastVideoTime, systemAudio: lastSystemAudioTime, microphone: lastMicrophoneTime))
                writer.finishWriting {
                    let ok = writer.status == .completed
                    var kept = ok
                    if !ok {
                        let e = writer.error as NSError?
                        recordingLog.error("finishing failed: \(e?.domain ?? "?", privacy: .public) \(e?.code ?? 0, privacy: .public) \(e?.localizedDescription ?? "unknown", privacy: .public); dropped \(self.droppedSamples, privacy: .public) samples")
                    }
                    self.queue.async { self.writer = nil }
                    // Even if the file could not be finished properly, keep it: the video is in there.
                    if !ok, let url,
                       let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size]) as? Int, size > 0 {
                        self.finishedWithProblem = true
                        kept = true
                    }
                    continuation.resume(returning: kept ? url : nil)
                }
            }
        }
    }

    // MARK: - SCStreamDelegate

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        recordingLog.notice("stream stopped by itself: \(error.localizedDescription, privacy: .public)")
        self.stream = nil
        Task {
            let url = await finishFile()
            onUnexpectedStop?(url)
        }
    }

    enum RecordingError: LocalizedError {
        case writerFailed, microphoneUnavailable, noMicrophoneTrack
        var errorDescription: String? {
            switch self {
            case .writerFailed: return "Could not create the video file."
            case .microphoneUnavailable: return "The microphone needs macOS 15 or later."
            case .noMicrophoneTrack: return "Start the recording with the microphone available to use it."
            }
        }
    }
}
