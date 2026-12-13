import Foundation
import Cocoa
import AsyncXPCConnection

final class XPCHelperClient: NSObject {
    nonisolated static let shared = XPCHelperClient()
    
    private let serviceName = "mildlyinteresting.notch.BoringNotchXPCHelper"
    
    private var remoteService: RemoteXPCService<BoringNotchXPCHelperProtocol>?
    private var connection: NSXPCConnection?
    private var lastKnownAuthorization: Bool?
    private var monitoringTask: Task<Void, Never>?
    
    deinit {
        connection?.invalidate()
        stopMonitoringAccessibilityAuthorization()
    }
    
    // MARK: - Connection Management (Main Actor Isolated)
    
    @MainActor
    private func ensureRemoteService() -> RemoteXPCService<BoringNotchXPCHelperProtocol> {
        if let existing = remoteService {
            return existing
        }
        
        let conn = NSXPCConnection(serviceName: serviceName)
        
        conn.interruptionHandler = { [weak self] in
            Task { @MainActor in
                self?.connection = nil
                self?.remoteService = nil
            }
        }
        
        conn.invalidationHandler = { [weak self] in
            Task { @MainActor in
                self?.connection = nil
                self?.remoteService = nil
            }
        }
        
        conn.resume()
        
        let service = RemoteXPCService<BoringNotchXPCHelperProtocol>(
            connection: conn,
            remoteInterface: BoringNotchXPCHelperProtocol.self
        )
        
        connection = conn
        remoteService = service
        return service
    }
    
    @MainActor
    private func getRemoteService() -> RemoteXPCService<BoringNotchXPCHelperProtocol>? {
        remoteService
    }
    
    @MainActor
    private func notifyAuthorizationChange(_ granted: Bool) {
        guard lastKnownAuthorization != granted else { return }
        lastKnownAuthorization = granted
        NotificationCenter.default.post(
            name: .accessibilityAuthorizationChanged,
            object: nil,
            userInfo: ["granted": granted]
        )
    }

    // MARK: - Monitoring
    nonisolated func startMonitoringAccessibilityAuthorization(every interval: TimeInterval = 3.0) {
        // Ensure only one monitor exists
        stopMonitoringAccessibilityAuthorization()
        monitoringTask = Task.detached { [weak self] in
            guard let self = self else { return }
            while !Task.isCancelled {
                // Call the helper method periodically which will notify on change
                _ = await self.isAccessibilityAuthorized()
                do {
                    try await Task.sleep(for: .seconds(interval))
                } catch { break }
            }
        }
    }

    nonisolated func stopMonitoringAccessibilityAuthorization() {
        monitoringTask?.cancel()
        monitoringTask = nil
    }

    // Expose whether the client is actively monitoring (useful for tests/debug)
    var isMonitoring: Bool {
        return monitoringTask != nil
    }
    
    // MARK: - Accessibility
    
    nonisolated func requestAccessibilityAuthorization() {
        Task {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            try? await service.withService { service in
                service.requestAccessibilityAuthorization()
            }
        }
    }
    
    nonisolated func isAccessibilityAuthorized() async -> Bool {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            let result: Bool = try await service.withContinuation { service, continuation in
                service.isAccessibilityAuthorized { authorized in
                    continuation.resume(returning: authorized)
                }
            }
            await MainActor.run {
                notifyAuthorizationChange(result)
            }
            return result
        } catch {
            return false
        }
    }
    
    nonisolated func ensureAccessibilityAuthorization(promptIfNeeded: Bool) async -> Bool {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            let result: Bool = try await service.withContinuation { service, continuation in
                service.ensureAccessibilityAuthorization(promptIfNeeded) { authorized in
                    continuation.resume(returning: authorized)
                }
            }
            await MainActor.run {
                notifyAuthorizationChange(result)
            }
            return result
        } catch {
            return false
        }
    }
    
    // MARK: - Keyboard Brightness
    
    nonisolated func isKeyboardBrightnessAvailable() async -> Bool {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            return try await service.withContinuation { service, continuation in
                service.isKeyboardBrightnessAvailable { available in
                    continuation.resume(returning: available)
                }
            }
        } catch {
            return false
        }
    }
    
    nonisolated func currentKeyboardBrightness() async -> Float? {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            let result: NSNumber? = try await service.withContinuation { service, continuation in
                service.currentKeyboardBrightness { value in
                    continuation.resume(returning: value)
                }
            }
            return result?.floatValue
        } catch {
            return nil
        }
    }
    
    nonisolated func setKeyboardBrightness(_ value: Float) async -> Bool {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            return try await service.withContinuation { service, continuation in
                service.setKeyboardBrightness(value) { success in
                    continuation.resume(returning: success)
                }
            }
        } catch {
            return false
        }
    }
    
    // MARK: - Clipboard history

    /// Presses ⌘V in the frontmost app via the helper. Returns false without Accessibility.
    nonisolated func postPasteKeystroke() async -> Bool {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            return try await service.withContinuation { service, continuation in
                service.postPasteKeystroke { success in
                    continuation.resume(returning: success)
                }
            }
        } catch {
            return false
        }
    }

    // MARK: - App volume mixer

    nonisolated func mixerSnapshot() async -> MixerSnapshot? {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            let data: Data? = try await service.withContinuation { service, continuation in
                service.mixerSnapshot { data in
                    continuation.resume(returning: data)
                }
            }
            guard let data else { return nil }
            return try? JSONDecoder().decode(MixerSnapshot.self, from: data)
        } catch {
            return nil
        }
    }

    /// Sets one app's volume (0...1). Returns false if the helper could not tap the app.
    nonisolated func setAppVolume(key: String, mainPID: Int32, gain: Float) async -> Bool {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            return try await service.withContinuation { service, continuation in
                service.setAppVolume(key: key, mainPID: mainPID, gain: gain) { success in
                    continuation.resume(returning: success)
                }
            }
        } catch {
            return false
        }
    }

    nonisolated func resetAppVolumes() async {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            let _: Bool = try await service.withContinuation { service, continuation in
                service.resetAppVolumes { success in
                    continuation.resume(returning: success)
                }
            }
        } catch {
            NSLog("Could not reset app volumes: \(error.localizedDescription)")
        }
    }

    // MARK: - Processes

    /// CPU time and memory for every process the helper may read. Empty if the helper is unreachable.
    nonisolated func processSnapshot() async -> [ProcessSample] {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            let data: Data? = try await service.withContinuation { service, continuation in
                service.processSnapshot { data in
                    continuation.resume(returning: data)
                }
            }
            guard let data else { return [] }
            return (try? JSONDecoder().decode([ProcessSample].self, from: data)) ?? []
        } catch {
            return []
        }
    }

    nonisolated func terminateProcess(pid: Int32, force: Bool) async -> Bool {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            return try await service.withContinuation { service, continuation in
                service.terminateProcess(pid: pid, force: force) { success in
                    continuation.resume(returning: success)
                }
            }
        } catch {
            return false
        }
    }

    // MARK: - Window management

    struct FocusedWindowInfo {
        /// Accessibility coordinates: origin top-left of the primary display, y down.
        let frame: CGRect
        let pid: Int32
        let windowHash: Int
    }

    /// The frontmost app's focused window, or nil without Accessibility, a window, or in full screen.
    nonisolated func focusedWindowInfo(pid: Int32) async -> FocusedWindowInfo? {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            let values: [NSNumber]? = try await service.withContinuation { service, continuation in
                service.focusedWindowInfo(pid: pid) { values in
                    continuation.resume(returning: values)
                }
            }
            guard let v = values, v.count == 6 else { return nil }
            return FocusedWindowInfo(
                frame: CGRect(x: v[0].doubleValue, y: v[1].doubleValue, width: v[2].doubleValue, height: v[3].doubleValue),
                pid: v[4].int32Value,
                windowHash: v[5].intValue
            )
        } catch {
            return nil
        }
    }

    /// Moves and resizes the focused window. Returns the frame it actually ended up with.
    nonisolated func setFocusedWindowFrame(pid: Int32, _ rect: CGRect) async -> CGRect? {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            let values: [NSNumber]? = try await service.withContinuation { service, continuation in
                service.setFocusedWindowFrame(
                    pid: pid, x: rect.origin.x, y: rect.origin.y, width: rect.size.width, height: rect.size.height
                ) { values in
                    continuation.resume(returning: values)
                }
            }
            guard let v = values, v.count == 4 else { return nil }
            return CGRect(x: v[0].doubleValue, y: v[1].doubleValue, width: v[2].doubleValue, height: v[3].doubleValue)
        } catch {
            return nil
        }
    }

    // MARK: - Screen Brightness

    nonisolated func isScreenBrightnessAvailable() async -> Bool {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            return try await service.withContinuation { service, continuation in
                service.isScreenBrightnessAvailable { available in
                    continuation.resume(returning: available)
                }
            }
        } catch {
            return false
        }
    }
    
    nonisolated func currentScreenBrightness() async -> Float? {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            let result: NSNumber? = try await service.withContinuation { service, continuation in
                service.currentScreenBrightness { value in
                    continuation.resume(returning: value)
                }
            }
            return result?.floatValue
        } catch {
            return nil
        }
    }
    
    nonisolated func setScreenBrightness(_ value: Float) async -> Bool {
        do {
            let service = await MainActor.run {
                ensureRemoteService()
            }
            return try await service.withContinuation { service, continuation in
                service.setScreenBrightness(value) { success in
                    continuation.resume(returning: success)
                }
            }
        } catch {
            return false
        }
    }
}

extension Notification.Name {
    static let accessibilityAuthorizationChanged = Notification.Name("accessibilityAuthorizationChanged")
}


