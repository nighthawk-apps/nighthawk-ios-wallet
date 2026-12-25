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

// MARK: - DM Contacts & Header
extension ChatView {
    var dmContactsList: some View {
        VStack(spacing: 0) {
            // With nobody in the list, the drawn themes have this button under the drawing.
            if emptyArt == nil {
                HStack(spacing: 12) {
                    Button(action: { store.send(.newDmTapped) }) {
                        HStack(spacing: 6) {
                            Image(systemName: "plus.circle.fill")
                                .font(.system(size: 14))
                            Text(L10n.Nighthawk.Chat.newDm)
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 13))
                        }
                        .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .nighthawkPill(tint: Asset.Colors.Nighthawk.peach.color)
                    }

                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }

            if let myKey = store.myDmPublicKey {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.Nighthawk.Chat.myPublicKeyCopied)
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 11))
                        .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                        .tracking(1.2)
                    Text(myKey)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(Asset.Colors.Nighthawk.textHeader.color.opacity(0.8))
                        .lineLimit(2)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(barColor(Asset.Colors.Nighthawk.navy.color.opacity(0.5)))
            }

            if store.dmContacts.isEmpty {
                VStack(spacing: 16) {
                    Spacer()
                    if let emptyArt {
                        EmptyChatArt(emptyArt)
                            .frame(maxWidth: 300)
                            .padding(.horizontal, 40)
                    } else {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 48))
                            .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color.opacity(0.4))
                    }

                    Text(L10n.Nighthawk.Chat.noDmContactsTitle)
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))
                        .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)

                    Text(L10n.Nighthawk.Chat.noDmContactsBody)
                        .multilineTextAlignment(.center)
                        .font(.custom(FontFamily.PulpDisplay.regular.name, size: 13))
                        .foregroundColor(Asset.Colors.Nighthawk.textMuted.color)
                        .padding(.horizontal, 40)
                    if emptyArt != nil {
                        Button(L10n.Nighthawk.Chat.newDm) { store.send(.newDmTapped) }
                            .buttonStyle(.nighthawkPrimary())
                    }
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(store.dmContacts) { contact in
                            dmContactRow(contact)
                                .onTapGesture {
                                    store.send(.dmContactSelected(contact))
                                }
                        }
                    }
                }
            }
        }
    }

    /// The sketch for the drawing in an empty list. High contrast leaves the drawing out.
    private var emptyArt: Sketch? {
        guard store.dmContacts.isEmpty, let sketch, !sketch.isPlain else { return nil }
        return sketch
    }

    /// The peer NHID only when this contact's signed card was verified. A stored nickname match
    /// must not supply an NHID the DM record itself does not vouch for.
    private func resolvedPeerNhid(for contact: DmContact, storedCard: NighthawkContact? = nil) -> String? {
        _ = storedCard
        return contact.verifiedNhId
    }

    private func formattedDmTimestamp(_ date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        return date.formatted(date: .abbreviated, time: .omitted)
    }

    func dmContactRow(_ contact: DmContact) -> some View {
        let convo = store.dmConversations.first { $0.id == contact.id }
        let isSelected = store.selectedDmContact?.id == contact.id
        let peerNhid = resolvedPeerNhid(for: contact)
        return HStack(spacing: 14) {
            initial(
                of: contact,
                size: 44,
                fontSize: 18,
                color: chatSelectionPinkBright,
                fill: chatSelectionPink.opacity(0.45)
            )

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(contact.contactLabel)
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 15))
                        .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                        .lineLimit(1)

                    if let peerNhid {
                        Text(NighthawkIdentityBridge.shortNhid(peerNhid))
                            .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 11))
                            .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color.opacity(0.85))
                            .lineLimit(1)
                    }
                }

                if let lastMsg = convo?.lastMessageText {
                    Text(lastMsg)
                        .font(.custom(FontFamily.PulpDisplay.regular.name, size: 13))
                        .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                        .lineLimit(1)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 4) {
                if let lastAt = convo?.lastMessageAt {
                    Text(formattedDmTimestamp(lastAt))
                        .font(StealthTheme.Chat.meta)
                        .foregroundColor(Asset.Colors.Nighthawk.textMuted.color)
                        .lineLimit(1)
                }

                if let unread = convo?.unreadCount, unread > 0 {
                    Text("\(unread)")
                        .font(.custom(FontFamily.PulpDisplay.bold.name, size: 11))
                        .foregroundColor(sketch == nil ? Asset.Colors.Nighthawk.textHeader.color : StealthTheme.Colors.onPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .nighthawkPill(fill: chatSelectionPinkBright)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(isSelected ? chatSelectionPink.opacity(0.4) : Color.clear)
    }

    /// The first letter of a name in a disc. The two drawn themes have a ring in the color of the name.
    private func initial(
        of contact: DmContact,
        size: CGFloat,
        fontSize: CGFloat,
        color: Color,
        fill: Color
    ) -> some View {
        let ink = sketch == nil
            ? color
            : ChatNickColor.foreground(sender: contact.contactLabel, isOutgoing: false, theme: themes.theme)
        return DrawnOrPlain { sketch in
            SketchRing(sketch, color: ink)
        } plain: {
            Circle()
                .fill(fill)
        }
        .frame(width: size, height: size)
        .overlay(
            Text(String(contact.contactLabel.prefix(1)).uppercased())
                .font(.custom(FontFamily.PulpDisplay.bold.name, size: fontSize))
                .foregroundColor(ink)
        )
    }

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

    @ViewBuilder
    var contactInfoSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let contact = store.selectedDmContact {
                        let card = NighthawkContactStore.findByNick(contact.contactLabel)
                        let peerNhid = resolvedPeerNhid(for: contact, storedCard: card)
                        let localNhid = (store.myNhid ?? ChatSecureStorage().nhidDisplay)?
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        let hasBothNhids = contact.signatureVerified
                            && (localNhid?.isEmpty == false)
                            && (peerNhid?.isEmpty == false)

                        Text(contact.contactLabel)
                            .font(.custom(FontFamily.PulpDisplay.bold.name, size: 20))
                            .foregroundColor(StealthTheme.Colors.textHeader)

                        if contact.signatureVerified, let peerNhid, !peerNhid.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.Nighthawk.ContactCard.nighthawkId.uppercased())
                                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 11))
                                    .foregroundColor(StealthTheme.Colors.textMuted)
                                    .tracking(1.2)
                                Text(peerNhid)
                                    .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 12))
                                    .foregroundColor(StealthTheme.Colors.textHeader)
                                    .textSelection(.enabled)
                            }
                        }

                        if contact.signatureVerified && contact.ratchetCapable {
                            Label(L10n.Nighthawk.ContactCard.pqVerified, systemImage: "checkmark.seal.fill")
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 13))
                                .foregroundColor(StealthTheme.Colors.statusSuccess)
                        }

                        if contact.signatureVerified, hasBothNhids, let localNhid, let peerNhid {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.Nighthawk.ContactCard.safetyNumber.uppercased())
                                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 11))
                                    .foregroundColor(StealthTheme.Colors.textMuted)
                                    .tracking(1.2)
                                Text(NighthawkContacts.safetyNumber(localNhid: localNhid, peerNhid: peerNhid))
                                    .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 13))
                                    .foregroundColor(StealthTheme.Colors.textHeader)
                                    .textSelection(.enabled)
                            }
                        } else {
                            Text(L10n.Nighthawk.ContactCard.unverified)
                                .font(.custom(FontFamily.PulpDisplay.regular.name, size: 13))
                                .foregroundColor(StealthTheme.Colors.textMuted)
                        }

                        let caps = contact.capabilities.isEmpty ? (card?.capabilities ?? []) : contact.capabilities
                        if !caps.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.Nighthawk.ContactCard.capabilities.uppercased())
                                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 11))
                                    .foregroundColor(StealthTheme.Colors.textMuted)
                                    .tracking(1.2)
                                Text(caps.joined(separator: " · "))
                                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 13))
                                    .foregroundColor(StealthTheme.Colors.textHeader)
                            }
                        }

                        let secure = ChatSecureStorage()
                        let myCard = NighthawkIdentityBridge.formatContactCard(
                            nhidRoot: secure.nhidRoot,
                            nhid: localNhid,
                            dmPublicKeyB58: contact.myPublicB58.isEmpty ? (store.myDmPublicKey ?? "") : contact.myPublicB58,
                            dmEpoch: secure.dmEpoch,
                            nickname: store.nickname.isEmpty ? nil : store.nickname
                        )
                        if !myCard.isEmpty {
                            ShareLink(item: myCard) {
                                Label(L10n.Nighthawk.ContactCard.shareMine, systemImage: "square.and.arrow.up")
                                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 14))
                                    .foregroundColor(StealthTheme.Colors.primary)
                            }
                            .padding(.top, 4)
                        }

                        Divider()
                            .overlay(StealthTheme.Colors.border)
                            .drawnRule()

                        Button(role: .destructive) {
                            confirmsDeleteThread = true
                        } label: {
                            Label(L10n.Nighthawk.ContactCard.deleteThread, systemImage: "trash")
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 14))
                                .foregroundColor(StealthTheme.Colors.statusDanger)
                        }
                        .alert(L10n.Nighthawk.ContactCard.deleteThread, isPresented: $confirmsDeleteThread) {
                            Button(L10n.Nighthawk.ContactCard.deleteThread, role: .destructive) {
                                showContactInfo = false
                                store.send(.deleteDmContactTapped(contact))
                            }
                            Button(L10n.General.cancel, role: .cancel) {}
                        } message: {
                            Text(L10n.Nighthawk.ContactCard.deleteThreadConfirm(contact.contactLabel))
                        }
                    }
                }
                .padding(20)
            }
            .applyNighthawkBackground()
            .nighthawkTopBar(leading: .close, title: L10n.Nighthawk.ContactCard.contactInfo) {
                showContactInfo = false
            }
        }
    }

    var dmConversationHeader: some View {
        let sideBySide = NighthawkLayout.showsSideBySideChat(windowWidth: windowWidth)
        return HStack(spacing: 8) {
            if !sideBySide {
                Button(action: { store.send(.dmBackTapped) }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(StealthTheme.Colors.primary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(L10n.General.back)
            }

            if let contact = store.selectedDmContact {
                let card = NighthawkContactStore.findByNick(contact.contactLabel)
                let peerNhid = resolvedPeerNhid(for: contact, storedCard: card)
                let subtitle = (contact.signatureVerified ? peerNhid : nil).map {
                    "\(NighthawkIdentityBridge.shortNhid($0)) · \(L10n.Nighthawk.Chat.e2eEncrypted)"
                } ?? L10n.Nighthawk.Chat.e2eEncrypted

                initial(
                    of: contact,
                    size: 32,
                    fontSize: 14,
                    color: StealthTheme.Colors.primary,
                    fill: StealthTheme.Colors.primary.opacity(0.2)
                )

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(contact.contactLabel)
                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 15))
                            .foregroundColor(StealthTheme.Colors.textHeader)
                        if contact.signatureVerified && contact.ratchetCapable {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 11))
                                .foregroundColor(StealthTheme.Colors.statusSuccess)
                                .accessibilityLabel(L10n.Nighthawk.ContactCard.pqVerified)
                        }
                    }
                    Text(subtitle)
                        .font(.custom(FontFamily.PulpDisplay.regular.name, size: 11))
                        .foregroundColor(StealthTheme.Colors.textMuted)
                        .lineLimit(1)
                }
            }

            Spacer()

            Image(systemName: "lock.fill")
                .font(.system(size: 14))
                .foregroundColor(StealthTheme.Colors.statusSuccess)

            let canCall = store.connectionState.isConnected
            Button(action: {
                guard canCall else {
                    permissionAlertMessage = L10n.Nighthawk.Calls.chatOffline
                    return
                }
                requestCallPermissions(video: false) { _ in
                    store.send(.audioCallTapped)
                }
            }) {
                Image(systemName: "phone.fill")
                    .font(.system(size: 16))
                    .foregroundColor(
                        canCall
                            ? StealthTheme.Colors.primary
                            : StealthTheme.Colors.textMuted.opacity(0.45)
                    )
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(L10n.Nighthawk.Calls.audioCall)

            Button(action: {
                guard canCall else {
                    permissionAlertMessage = L10n.Nighthawk.Calls.chatOffline
                    return
                }
                requestCallPermissions(video: true) { camOk in
                    if camOk {
                        store.send(.videoCallTapped)
                    } else {
                        store.send(.audioCallTapped)
                    }
                }
            }) {
                Image(systemName: "video.fill")
                    .font(.system(size: 16))
                    .foregroundColor(
                        canCall
                            ? StealthTheme.Colors.primary
                            : StealthTheme.Colors.textMuted.opacity(0.45)
                    )
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(L10n.Nighthawk.Calls.videoCall)

            Button(action: { showContactInfo = true }) {
                Image(systemName: "info.circle")
                    .font(.system(size: 16))
                    .foregroundColor(StealthTheme.Colors.textMuted)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(L10n.Nighthawk.ContactCard.contactInfo)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .modify {
            if sketch == nil {
                $0
                    .background(StealthTheme.Colors.surfaceVariant)
                    .overlay(
                        Rectangle()
                            .fill(StealthTheme.Colors.border)
                            .frame(height: 1)
                            .drawnRule(),
                        alignment: .bottom
                    )
            } else {
                $0
                    .nighthawkBox(10, fill: StealthTheme.Colors.surfaceVariant, line: StealthTheme.Colors.border)
                    .padding(.horizontal, 8)
            }
        }
    }
}
