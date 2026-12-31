//
//  ChatView+Calls.swift
//  Home
//
//  Permissions, status banner and video strip of a call for ChatView.
//

import AVFoundation
import ComposableArchitecture
import Generated
import Models
import SwiftUI
import UIComponents

// MARK: - Calls
extension ChatView {
    func requestCallPermissions(video: Bool, onGranted: @escaping (_ cameraGranted: Bool) -> Void) {
        AVCaptureDevice.requestAccess(for: .audio) { audioOk in
            guard audioOk else {
                DispatchQueue.main.async {
                    permissionAlertMessage = L10n.Nighthawk.Calls.micNeeded
                }
                return
            }
            if !video {
                DispatchQueue.main.async { onGranted(false) }
                return
            }
            AVCaptureDevice.requestAccess(for: .video) { videoOk in
                DispatchQueue.main.async {
                    onGranted(videoOk)
                }
            }
        }
    }

    @ViewBuilder
    var callStatusBanner: some View {
        if let phase = store.callPhase, let peer = store.callPeer, !peer.isEmpty {
            let statusColor: Color = {
                switch phase {
                case .active:
                    return store.callMediaLinked ? StealthTheme.Colors.statusSuccess : StealthTheme.Colors.statusWarning
                case .outgoing, .incoming:
                    return StealthTheme.Colors.statusWarning
                case .ended:
                    return StealthTheme.Colors.statusDanger
                }
            }()
            let accentColor = (phase == .active && store.callMediaLinked)
                ? StealthTheme.Colors.statusSuccess
                : StealthTheme.Colors.primary

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    StatusDot(color: statusColor, size: 9)
                    Image(systemName: store.callVideo ? "video.fill" : "phone.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(accentColor)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(peer)
                            .font(.custom(FontFamily.PulpDisplay.bold.name, size: 14))
                            .foregroundColor(StealthTheme.Colors.textHeader)
                            .lineLimit(1)
                        Text(callStatusText(phase))
                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                            .foregroundColor(accentColor)
                            .lineLimit(2)
                        let metaParts: [String] = [
                            store.callSasCode.map { "Code \($0) · compare with your contact" },
                            store.callPeerMuted ? L10n.Nighthawk.Calls.peerMuted : nil
                        ].compactMap { $0 }
                        if !metaParts.isEmpty {
                            Text(metaParts.joined(separator: " · "))
                                .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 10))
                                .foregroundColor(StealthTheme.Colors.textMuted)
                        }
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    store.send(.openCallThreadTapped)
                }

                HStack(spacing: 10) {
                    switch phase {
                    case .incoming:
                        if store.callVideo {
                            Button {
                                requestCallPermissions(video: true) { camOk in
                                    if camOk {
                                        store.send(.answerCallTapped)
                                    } else {
                                        store.send(.answerCallAudioOnlyTapped)
                                    }
                                }
                            } label: {
                                Label(L10n.Nighthawk.Calls.acceptVideo, systemImage: "video.fill")
                                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .nighthawkPill(fill: StealthTheme.Colors.primary)
                                    .foregroundColor(StealthTheme.Colors.onPrimary)
                            }
                            Button {
                                requestCallPermissions(video: false) { _ in
                                    store.send(.answerCallAudioOnlyTapped)
                                }
                            } label: {
                                Label(L10n.Nighthawk.Calls.audioOnly, systemImage: "phone.fill")
                                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .nighthawkPill(line: StealthTheme.Colors.border)
                                    .foregroundColor(StealthTheme.Colors.textHeader)
                            }
                        } else {
                            Button {
                                requestCallPermissions(video: false) { _ in
                                    store.send(.answerCallTapped)
                                }
                            } label: {
                                Label(L10n.Nighthawk.Calls.accept, systemImage: "phone.fill")
                                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .nighthawkPill(fill: StealthTheme.Colors.primary)
                                    .foregroundColor(StealthTheme.Colors.onPrimary)
                            }
                        }
                        Button {
                            store.send(.declineCallTapped)
                            store.send(.dismissCallBannerTapped)
                        } label: {
                            Label(L10n.Nighthawk.Calls.decline, systemImage: "phone.down.fill")
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .nighthawkPill(line: StealthTheme.Colors.statusDanger.opacity(0.65))
                                .foregroundColor(StealthTheme.Colors.statusDanger)
                        }

                    case .outgoing, .active:
                        Button {
                            store.send(.toggleCallMuteTapped)
                        } label: {
                            Label(
                                store.callMuted ? "Unmute" : "Mute",
                                systemImage: store.callMuted ? "mic.slash.fill" : "mic.fill"
                            )
                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .nighthawkPill(line: StealthTheme.Colors.border)
                            .foregroundColor(StealthTheme.Colors.textHeader)
                        }

                        if store.callVideo {
                            Button {
                                store.send(.toggleCallVideoTapped)
                            } label: {
                                Label(
                                    store.callVideoEnabled ? L10n.Nighthawk.Calls.cameraOn : L10n.Nighthawk.Calls.cameraOff,
                                    systemImage: store.callVideoEnabled ? "video.fill" : "video.slash.fill"
                                )
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .nighthawkPill(line: StealthTheme.Colors.border)
                                .foregroundColor(StealthTheme.Colors.textHeader)
                            }
                        }

                        Button {
                            store.send(.endCallTapped)
                            store.send(.dismissCallBannerTapped)
                        } label: {
                            Label(L10n.Nighthawk.Calls.end, systemImage: "phone.down.fill")
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .nighthawkPill(fill: StealthTheme.Colors.statusDanger)
                                .foregroundColor(StealthTheme.Colors.onDanger)
                        }

                    case .ended:
                        Button(L10n.Nighthawk.Calls.dismiss) {
                            store.send(.dismissCallBannerTapped)
                        }
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                        .foregroundColor(StealthTheme.Colors.primary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(StealthTheme.Colors.surfaceVariant)
            .overlay(
                Rectangle()
                    .fill(StealthTheme.Colors.border)
                    .frame(height: 1)
                    .drawnRule(),
                alignment: .bottom
            )
        }
    }

    func callStatusText(_ phase: Chat.State.CallPhase) -> String {
        switch phase {
        case .outgoing:
            if store.callPeerRinging {
                return store.callVideo ? L10n.Nighthawk.Calls.ringingVideo : L10n.Nighthawk.Calls.ringing
            }
            return store.callVideo ? L10n.Nighthawk.Calls.callingVideo : L10n.Nighthawk.Calls.calling
        case .incoming:
            return store.callVideo ? L10n.Nighthawk.Calls.incomingVideo : L10n.Nighthawk.Calls.incomingAudio
        case .active:
            if store.callMediaLinked {
                return L10n.Nighthawk.Calls.inCallWith(store.callIcePolicySummary)
            }
            if store.callIcePolicySummary == NhCallIceConfig.relayMissingSummary {
                return store.callIcePolicySummary
            }
            return store.callVideo ? L10n.Nighthawk.Calls.connectingVideo : L10n.Nighthawk.Calls.connectingAudio
        case .ended:
            return L10n.Nighthawk.Calls.ended
        }
    }

    @ViewBuilder
    var callVideoStrip: some View {
        CallVideoStripView(localVideoEnabled: store.callVideoEnabled, peerCameraOn: store.callPeerCameraOn)
            .frame(height: 176)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(StealthTheme.Colors.surfaceVariant.opacity(0.95))
            .overlay(
                Rectangle()
                    .fill(StealthTheme.Colors.border)
                    .frame(height: 1)
                    .drawnRule(),
                alignment: .bottom
            )
    }
}
