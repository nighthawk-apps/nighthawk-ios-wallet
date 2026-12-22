//
//  ChatView+Sections.swift
//  Home
//
//  Connected channels, DM contacts, message list, compose bar, and pay sheet for ChatView.
//

import AVFoundation
import ComposableArchitecture
import CoreImage
import DarkfiCore
import Generated
import Models
import SubsonicClient
import SwiftUI
import UIComponents
import UIKit
import WalletStorage

// MARK: - Live Video Strip
struct CallVideoStripView: View {
    let localVideoEnabled: Bool
    let peerCameraOn: Bool
    @State private var remoteImage: CGImage?
    @State private var previewSession: AVCaptureSession?
    private static let ciContext = CIContext(options: nil)

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.black.opacity(0.75))
                if let remoteImage, peerCameraOn {
                    Image(decorative: remoteImage, scale: 1.0, orientation: .up)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    Text(remoteImage == nil ? L10n.Nighthawk.Calls.waitingForVideo : L10n.Nighthawk.Calls.cameraOff)
                        .font(.custom(FontFamily.PulpDisplay.regular.name, size: 12))
                        .foregroundColor(StealthTheme.Colors.textMuted)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(StealthTheme.Colors.border, lineWidth: 1)
            )

            if localVideoEnabled, let previewSession {
                LocalCapturePreviewView(session: previewSession)
                    .frame(width: 84, height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(StealthTheme.Colors.primary.opacity(0.8), lineWidth: 1)
                    )
                    .padding(8)
            }
        }
        .onAppear {
            NhRtcMediaController.shared.onRemotePicture = { picture in
                let ciImage = CIImage(cvPixelBuffer: picture.pixels).oriented(picture.orientation)
                guard let cgImage = Self.ciContext.createCGImage(ciImage, from: ciImage.extent) else { return }
                DispatchQueue.main.async {
                    remoteImage = cgImage
                }
            }
            previewSession = NhRtcMediaController.shared.localCaptureSession
        }
        .task(id: localVideoEnabled) {
            guard localVideoEnabled else {
                previewSession = nil
                return
            }
            for _ in 0..<15 {
                if let sess = NhRtcMediaController.shared.localCaptureSession {
                    previewSession = sess
                    break
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
        .onDisappear {
            NhRtcMediaController.shared.onRemotePicture = nil
        }
    }
}

private struct LocalCapturePreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    class PreviewUIView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer {
            // swiftlint:disable:next force_cast
            layer as! AVCaptureVideoPreviewLayer
        }
    }

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.backgroundColor = .black
        view.previewLayer.videoGravity = .resizeAspectFill
        view.previewLayer.session = session
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        if uiView.previewLayer.session !== session {
            uiView.previewLayer.session = session
        }
    }

    static func dismantleUIView(_ uiView: PreviewUIView, coordinator: ()) {
        uiView.previewLayer.session = nil
    }
}
