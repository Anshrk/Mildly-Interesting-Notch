//
//  ScreenRecordingManager.swift
//  boringNotch
//
//  Screen recording: choose what to record, show progress in the notch, finish
//  the file safely. The actual recording is done by RecordingEngine.
//

import AVFoundation
import AppKit
import Defaults
import KeyboardShortcuts
import ScreenCaptureKit

@MainActor
final class ScreenRecordingManager: ObservableObject {
    static let shared = ScreenRecordingManager()

    enum State: Equatable {
        case idle
        /// The area is chosen; the notch shows options and waits for Start.
        case ready
        case countdown(Int)
        case recording
        case finishing
        /// Done. The URL is nil if nothing could be saved.
        case finished(URL?)
    }

    enum Mode { case area, fullscreen }

    @Published private(set) var state: State = .idle
    @Published private(set) var elapsed: TimeInterval = 0
    /// Whether the microphone is being recorded right now.
    @Published private(set) var microphoneOn = false
    /// Whether the recording has a microphone track, so it can be switched on and off.
    @Published private(set) var microphoneAvailable = false
    @Published private(set) var message: String?
    @Published private(set) var systemAudioOn = false

    // Choices for the recording about to start (the ready panel). They start from the settings.
    @Published private(set) var microphoneChoice = false
    @Published var systemAudioChoice = true
    @Published private(set) var readyDescription = ""

    /// Set by the app delegate: closes the notch, so it is not open while recording.
    var hideNotch: (() -> Void)?

    var microphoneSupported: Bool {
        if #available(macOS 15.0, *) { return true }
        return false
    }

    /// Set by the app delegate: opens the notch on the Recording tab.
    var showInNotch: (() -> Void)?

    /// The tab exists from the start of a recording until you press Done.
    var isActive: Bool { state != .idle }

    private var engine: RecordingEngine?
    private var overlay: SelectionOverlay?
    private var scopedFolder: URL?
    private var startDate = Date()
    private var timerTask: Task<Void, Never>?
    private var expiry: Task<Void, Never>?
    private var messageTask: Task<Void, Never>?
    private var countdownCancelled = false
    private var pendingTarget: Target?
    private var readyTimeout: Task<Void, Never>?
    private var registered = false

    private let shortcuts: [(KeyboardShortcuts.Name, Mode)] = [
        (.recordingArea, .area),
        (.recordingFullscreen, .fullscreen),
    ]

    private init() {}

    // MARK: - Setup

    func start() {
        if !registered {
            registered = true
            for (name, mode) in shortcuts {
                KeyboardShortcuts.onKeyDown(for: name) { [weak self] in self?.toggle(mode) }
            }
        }
        applyEnabledState()
    }

    /// While disabled the hotkeys are released, so other apps can use those key combinations.
    func applyEnabledState() {
        guard registered else { return }
        let names = shortcuts.map(\.0)
        if Defaults[.recordingEnabled] {
            KeyboardShortcuts.enable(names)
        } else {
            KeyboardShortcuts.disable(names)
        }
    }

    func resetShortcuts() {
        KeyboardShortcuts.reset(shortcuts.map(\.0))
    }

    // MARK: - Start and stop

    /// The shortcut: starts a recording, or stops the one in progress.
    func toggle(_ mode: Mode) {
        guard Defaults[.recordingEnabled] else { return }
        switch state {
        case .recording:
            Task { await stop() }
        case .ready:
            Task { await startRecording() }
        case .countdown:
            countdownCancelled = true
        case .finishing:
            break
        case .idle, .finished:
            guard overlay == nil else { return }  // already choosing an area
            Task { await prepare(mode) }
        }
    }

    private enum Target {
        case area(CGRect, NSScreen)
        case window(CGWindowID)
        case screen(NSScreen)
    }

    /// Step 1: choose what to record, then show the options in the notch.
    private func prepare(_ mode: Mode) async {
        if case .finished = state { dismiss() }
        guard ScreenshotManager.shared.ensureScreenAccess() else { return }

        let target: Target
        let description: String
        switch mode {
        case .fullscreen:
            let mouse = NSEvent.mouseLocation
            guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
            target = .screen(screen)
            description = "Full screen"
        case .area:
            switch await pickTarget() {
            case .area(let rect, let screen):
                target = .area(rect, screen)
                description = "Area \(Int(rect.width * screen.backingScaleFactor)) × \(Int(rect.height * screen.backingScaleFactor))"
            case .window(let id):
                target = .window(id)
                description = "Window"
            case .cancelled:
                return
            }
        }

        pendingTarget = target
        readyDescription = description
        microphoneChoice = Defaults[.recordingMicrophone] && microphoneSupported
        systemAudioChoice = Defaults[.recordingSystemAudio]
        message = nil
        state = .ready
        showInNotch?()

        // A forgotten panel does not wait forever.
        readyTimeout?.cancel()
        readyTimeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(120))
            guard !Task.isCancelled else { return }
            self?.cancelReady()
        }
    }

    func cancelReady() {
        guard state == .ready else { return }
        readyTimeout?.cancel()
        pendingTarget = nil
        state = .idle
        if BoringViewCoordinator.shared.currentView == .recording {
            BoringViewCoordinator.shared.currentView = .home
        }
    }

    /// Turns the microphone on or off in the ready panel. Asks macOS for permission if it is needed.
    func setReadyMicrophone(_ on: Bool) {
        guard state == .ready else { return }
        guard microphoneSupported else {
            show("The microphone needs macOS 15 or later")
            return
        }
        guard on else {
            microphoneChoice = false
            return
        }
        Task {
            if await Self.microphonePermitted(askIfNeeded: true) {
                microphoneChoice = true
            } else {
                show("Microphone access is off. Allow it in System Settings → Privacy & Security → Microphone.")
            }
        }
    }

    /// Step 2: Start was pressed (or the shortcut again). The notch closes and recording begins.
    func startRecording() async {
        guard state == .ready, let target = pendingTarget else { return }
        readyTimeout?.cancel()
        pendingTarget = nil
        hideNotch?()

        let microphoneTrack = await prepareMicrophone(wanted: microphoneChoice)
        let wantsMicrophone = microphoneTrack && microphoneChoice

        // Countdown, shown as a message in the middle of the screen so the notch can stay closed.
        let countdown = Defaults[.recordingCountdown]
        if countdown > 0 {
            countdownCancelled = false
            for remaining in stride(from: countdown, to: 0, by: -1) {
                state = .countdown(remaining)
                ScreenshotToast.show("Recording in \(remaining)…  (press the shortcut to cancel)")
                try? await Task.sleep(for: .seconds(1))
                if countdownCancelled {
                    state = .idle
                    return
                }
            }
        }
        // Let the picker and messages finish disappearing.
        try? await Task.sleep(for: .milliseconds(250))

        guard let destination = RecordingStore.nextDestination() else {
            state = .idle
            ScreenshotToast.show("Could not create the recordings folder")
            return
        }

        do {
            let config = try await makeConfig(
                target: target, destination: destination,
                microphoneTrack: microphoneTrack, microphoneOn: wantsMicrophone
            )
            let engine = RecordingEngine()
            engine.onUnexpectedStop = { [weak self] url in
                Task { @MainActor in self?.finished(url) }
            }
            try await engine.start(config)
            self.engine = engine
            scopedFolder = destination.scopedFolder
            microphoneAvailable = microphoneTrack
            microphoneOn = wantsMicrophone
            systemAudioOn = config.systemAudio
            startDate = Date()
            elapsed = 0
            state = .recording
            startTimer()
            // The notch stays closed. The timer and Stop button are there if you open it, and the shortcut stops.
        } catch {
            destination.scopedFolder?.stopAccessingSecurityScopedResource()
            state = .idle
            report(error)
        }
    }

    /// The area picker, as an async call.
    private func pickTarget() async -> CaptureSelection {
        await withCheckedContinuation { continuation in
            let overlay = SelectionOverlay()
            self.overlay = overlay
            overlay.begin(startInWindowMode: false, allowWindowSwitch: true) { [weak self] selection in
                self?.overlay = nil
                continuation.resume(returning: selection)
            }
        }
    }

    func stop() async {
        guard state == .recording, let engine else { return }
        state = .finishing
        timerTask?.cancel()
        let url = await engine.stop()
        let problem = engine.finishedWithProblem
        self.engine = nil
        finished(url, problem: problem)
    }

    /// Reached when a recording ends, either from Stop or because the stream ended by itself.
    private func finished(_ url: URL?, problem: Bool = false) {
        guard state == .recording || state == .finishing else { return }
        // Read this before the engine is released.
        let problem = problem || (engine?.finishedWithProblem ?? false)
        let endedByItself = (state == .recording)
        timerTask?.cancel()
        engine = nil
        scopedFolder?.stopAccessingSecurityScopedResource()
        scopedFolder = nil
        state = .finished(url)
        if url == nil {
            ScreenshotToast.show("Nothing was recorded")
        } else if problem {
            ScreenshotToast.show("Saved, but the file may be cut short.")
        } else if endedByItself {
            ScreenshotToast.show("Recording ended early. What was recorded is saved.")
        }
        showInNotch?()
        expiry?.cancel()
        expiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(600))
            guard !Task.isCancelled else { return }
            self?.dismiss()
        }
    }

    /// Called when the app quits: finishes the file so it is complete and playable.
    func finishForQuit() {
        guard let engine, state == .recording else { return }
        engine.stopSynchronously(timeout: 5)
    }

    func dismiss() {
        expiry?.cancel()
        expiry = nil
        guard state != .recording, state != .finishing, state != .ready else { return }
        state = .idle
        if BoringViewCoordinator.shared.currentView == .recording {
            BoringViewCoordinator.shared.currentView = .home
        }
    }

    // MARK: - While recording

    func setMicrophone(_ on: Bool) {
        guard state == .recording, let engine else { return }
        Task {
            if on, !(await Self.microphonePermitted(askIfNeeded: true)) {
                show("Microphone access is off")
                return
            }
            do {
                try await engine.setMicrophone(on)
                microphoneOn = on
                show(on ? "Microphone on" : "Microphone off")
            } catch {
                show(error.localizedDescription)
            }
        }
    }

    func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private func startTimer() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self, !Task.isCancelled else { return }
                self.elapsed = Date().timeIntervalSince(self.startDate)
            }
        }
    }

    private func show(_ text: String) {
        message = text
        messageTask?.cancel()
        messageTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            self?.message = nil
        }
    }

    // MARK: - Building the capture

    /// A pixel size the H.264 encoder accepts: rounded, at least 2 and even.
    static func evenDimension(_ value: CGFloat) -> Int {
        let rounded = max(2, Int(value.rounded()))
        return rounded - rounded % 2
    }

    private func makeConfig(
        target: Target, destination: RecordingStore.Destination, microphoneTrack: Bool, microphoneOn: Bool
    ) async throws -> RecordingEngine.Config {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        // The notch and other windows of this app are left out of the recording.
        let ownApps = content.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
        let fps = Defaults[.recordingFPS]

        let even = Self.evenDimension
        func display(for screen: NSScreen) throws -> SCDisplay {
            let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            guard let found = content.displays.first(where: { $0.displayID == number?.uint32Value }) else {
                throw RecordingFailure.noDisplay
            }
            return found
        }

        let filter: SCContentFilter
        let width: Int
        let height: Int
        var sourceRect: CGRect?

        switch target {
        case .screen(let screen):
            let scale = screen.backingScaleFactor
            filter = SCContentFilter(display: try display(for: screen), excludingApplications: ownApps, exceptingWindows: [])
            width = even(screen.frame.width * scale)
            height = even(screen.frame.height * scale)
        case .area(let rect, let screen):
            let scale = screen.backingScaleFactor
            filter = SCContentFilter(display: try display(for: screen), excludingApplications: ownApps, exceptingWindows: [])
            sourceRect = ScreenshotManager.displayRect(for: rect, onScreenFrame: screen.frame)
            width = even(rect.width * scale)
            height = even(rect.height * scale)
        case .window(let id):
            guard let window = content.windows.first(where: { $0.windowID == id }) else { throw RecordingFailure.noWindow }
            filter = SCContentFilter(desktopIndependentWindow: window)
            let scale = NSScreen.main?.backingScaleFactor ?? 2
            width = even(window.frame.width * scale)
            height = even(window.frame.height * scale)
        }

        return RecordingEngine.Config(
            filter: filter, width: width, height: height, sourceRect: sourceRect, fps: fps,
            showsCursor: Defaults[.recordingCursor],
            systemAudio: systemAudioChoice,
            microphoneTrack: microphoneTrack, microphoneOn: microphoneOn,
            outputURL: destination.url
        )
    }

    // MARK: - Microphone permission

    /// True if the recording can have a microphone track: macOS 15 or later, and permission granted
    /// (asked for now if the microphone is wanted and permission was never decided).
    private func prepareMicrophone(wanted: Bool) async -> Bool {
        guard #available(macOS 15.0, *) else { return false }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined:
            // Only ask when the microphone is actually wanted.
            guard wanted else { return false }
            return await Self.microphonePermitted(askIfNeeded: true)
        default: return false
        }
    }

    static func microphonePermitted(askIfNeeded: Bool) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: return true
        case .notDetermined: return askIfNeeded ? await AVCaptureDevice.requestAccess(for: .audio) : false
        default: return false
        }
    }

    // MARK: - Errors

    private enum RecordingFailure: LocalizedError {
        case noDisplay, noWindow
        var errorDescription: String? {
            switch self {
            case .noDisplay: return "Could not find that display."
            case .noWindow: return "That window is no longer on screen."
            }
        }
    }

    private func report(_ error: Error) {
        if (error as? SCStreamError)?.code == .userDeclined {
            ScreenshotManager.shared.showScreenRecordingAlert()
        } else {
            ScreenshotToast.show("Recording failed: \(error.localizedDescription)")
        }
    }
}
