//
//  WebcamView.swift
//  boringNotch
//
//  Created by Harsh Vardhan  Goswami  on 19/08/24.
//

import AVFoundation
import Defaults
import SwiftUI

struct CameraPreviewView: View {
    @EnvironmentObject var vm: BoringViewModel
    @ObservedObject var webcamManager: WebcamManager
    
    // Track if authorization request is in progress to avoid multiple requests
    @State private var isRequestingAuthorization: Bool = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                if let previewLayer = webcamManager.previewLayer {
                    CameraPreviewLayerView(previewLayer: previewLayer)
                        .scaleEffect(x: webcamManager.isMirrored ? -1 : 1, y: 1)
                        .clipShape(RoundedRectangle(cornerRadius: Defaults[.mirrorShape] == .rectangle ? !Defaults[.cornerRadiusScaling] ? MusicPlayerImageSizes.cornerRadiusInset.closed : MusicPlayerImageSizes.cornerRadiusInset.opened : 100))
                        .frame(width: geometry.size.width, height: geometry.size.width)
                        .opacity(webcamManager.isSessionRunning ? 1 : 0)
                }

                if !webcamManager.isSessionRunning {
                    ZStack {
                        RoundedRectangle(cornerRadius: Defaults[.mirrorShape] == .rectangle ? !Defaults[.cornerRadiusScaling] ? MusicPlayerImageSizes.cornerRadiusInset.closed : 12 : 100)
                            .fill(Color(red: 20/255, green: 20/255, blue: 20/255))
                            .strokeBorder(.white.opacity(0.04), lineWidth: 1)
                            .frame(width: geometry.size.width, height: geometry.size.width)
                        VStack(spacing: 8) {
                            Image(systemName: webcamManager.authorizationStatus == .denied ? "exclamationmark.triangle" : "web.camera")
                                .foregroundStyle(.gray)
                                .font(.system(size: geometry.size.width/3.5))
                            Text(webcamManager.authorizationStatus == .denied ? "Access Denied" : "Mirror")
                                .font(.caption2)
                                .foregroundColor(.gray)
                        }
                    }
                }
            }
            .onTapGesture {
                handleCameraTap()
            }
            .onDisappear {
                webcamManager.stopSession()
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
    
    private func handleCameraTap() {
        if isRequestingAuthorization {
            return // Prevent multiple authorization requests
        }
        
        switch webcamManager.authorizationStatus {
        case .authorized:
            if webcamManager.isSessionRunning {
                webcamManager.stopSession()
            } else if webcamManager.cameraAvailable {
                webcamManager.startSession()
            }
        case .denied, .restricted:
            DispatchQueue.main.async {
                let alert = NSAlert()
                alert.messageText = "Camera Access Required"
                alert.informativeText = "Please allow camera access in System Settings to use the mirror feature."
                alert.addButton(withTitle: "Open System Settings")
                alert.addButton(withTitle: "Cancel")

                if alert.runModal() == .alertFirstButtonReturn {
                    if let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                        NSWorkspace.shared.open(settingsURL)
                    }
                }
            }
        case .notDetermined:
            isRequestingAuthorization = true
            webcamManager.checkAndRequestVideoAuthorization()
            // Reset the request flag after a reasonable delay
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                isRequestingAuthorization = false
            }
        @unknown default:
            break
        }
    }
}

struct CameraPreviewLayerView: NSViewRepresentable {
    let previewLayer: AVCaptureVideoPreviewLayer

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        previewLayer.frame = view.bounds
        previewLayer.videoGravity = .resizeAspectFill
        view.layer = previewLayer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.frame = nsView.bounds
        CATransaction.commit()
    }
}

/// Camera tab: a larger mirror that runs only while the tab is visible.
struct CameraTabView: View {
    @ObservedObject var webcamManager = WebcamManager.shared

    @State private var flashOpacity: Double = 0

    private let size = CGSize(width: 200, height: 140)

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14)
                .fill(Color(white: 0.08))

            if let previewLayer = webcamManager.previewLayer {
                CameraPreviewLayerView(previewLayer: previewLayer)
                    .scaleEffect(x: webcamManager.isMirrored ? -1 : 1, y: 1) // mirrored, like a real mirror
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .opacity(webcamManager.isSessionRunning ? 1 : 0)
                    .animation(.easeOut(duration: 0.25), value: webcamManager.isSessionRunning)
            }

            if webcamManager.isSessionRunning {
                controls
            }

            // Brief white flash when a photo is taken.
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.white)
                .opacity(flashOpacity)
                .allowsHitTesting(false)

            if !webcamManager.isSessionRunning {
                VStack(spacing: 6) {
                    Image(systemName: statusIcon)
                        .font(.system(size: 22))
                    Text(statusText)
                        .font(.system(size: 11))
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.gray)
            }
        }
        .frame(width: size.width, height: size.height)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            if webcamManager.authorizationStatus == .denied || webcamManager.authorizationStatus == .restricted,
               let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                NSWorkspace.shared.open(url)
            }
        }
        .onAppear(perform: start)
        // Leaving the tab or closing the notch turns the camera (and its green light) off.
        .onDisappear { webcamManager.stopSession() }
        .onChange(of: webcamManager.authorizationStatus) { _, _ in start() }
        .onChange(of: webcamManager.cameraAvailable) { _, _ in start() }
        .onChange(of: webcamManager.shutterCount) { _, _ in
            flashOpacity = 0.85
            withAnimation(.easeOut(duration: 0.35)) { flashOpacity = 0 }
        }
    }

    /// Flip, shutter and (with more than one camera) switch buttons, over the bottom of the preview.
    private var controls: some View {
        VStack {
            if let status = webcamManager.photoStatus {
                Text(status)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.black.opacity(0.6)))
                    .transition(.opacity)
                    .padding(.top, 6)
            }
            Spacer()
            HStack(spacing: 14) {
                cameraButton(
                    "arrow.left.and.right.righttriangle.left.righttriangle.right",
                    help: webcamManager.isMirrored ? "Show true (un-mirrored) view" : "Show mirrored view"
                ) { webcamManager.isMirrored.toggle() }

                Button { webcamManager.takePhoto() } label: {
                    ZStack {
                        Circle().strokeBorder(Color.white, lineWidth: 2).frame(width: 30, height: 30)
                        Circle().fill(Color.white).frame(width: 22, height: 22)
                    }
                }
                .buttonStyle(.plain)
                .help("Take photo")

                if webcamManager.cameraCount > 1 {
                    cameraButton("camera.rotate", help: "Switch camera") { webcamManager.switchCamera() }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.black.opacity(0.45)))
            .padding(.bottom, 8)
        }
        .animation(.easeOut(duration: 0.2), value: webcamManager.photoStatus)
    }

    private func cameraButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private func start() {
        switch webcamManager.authorizationStatus {
        case .authorized:
            if webcamManager.cameraAvailable && !webcamManager.isSessionRunning {
                webcamManager.startSession()
            } else if !webcamManager.cameraAvailable {
                webcamManager.checkCameraAvailability()
            }
        case .notDetermined:
            webcamManager.checkAndRequestVideoAuthorization()
        default:
            break
        }
    }

    private var statusIcon: String {
        switch webcamManager.authorizationStatus {
        case .denied, .restricted: return "exclamationmark.triangle"
        default: return webcamManager.cameraAvailable ? "web.camera" : "video.slash"
        }
    }

    private var statusText: String {
        switch webcamManager.authorizationStatus {
        case .denied, .restricted: return "Camera access is off.\nClick to open System Settings."
        default: return webcamManager.cameraAvailable ? "Starting camera…" : "No camera found"
        }
    }
}

#Preview {
    CameraPreviewView(webcamManager: .shared)
}
