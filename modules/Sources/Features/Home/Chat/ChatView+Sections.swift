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

// MARK: - Connected State & Channels
extension ChatView {
    var connectedView: some View {
        let sideBySide = NighthawkLayout.showsSideBySideChat(windowWidth: windowWidth)
        return VStack(spacing: 0) {
            switch store.selectedTab {
            case .channels:
                if sideBySide {
                    HStack(spacing: 0) {
                        channelColumn
                            .frame(width: 280)
                        Rectangle()
                            .fill(Asset.Colors.Nighthawk.steelBorder.color)
                            .frame(width: 1)
                        channelThread
                    }
                } else {
                    channelThread
                }
            case .direct:
                if sideBySide {
                    HStack(spacing: 0) {
                        dmContactsList
                            .frame(width: 320)
                        Rectangle()
                            .fill(Asset.Colors.Nighthawk.steelBorder.color)
                            .frame(width: 1)
                        if store.selectedDmContact != nil {
                            VStack(spacing: 0) {
                                dmConversationHeader
                                messagesList
                                composeBar
                            }
                        } else {
                            Text(L10n.Nighthawk.Chat.noDmContactsTitle)
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))
                                .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                } else if store.selectedDmContact != nil {
                    VStack(spacing: 0) {
                        dmConversationHeader
                        messagesList
                        composeBar
                    }
                } else {
                    dmContactsList
                }
            }
        }
    }

    var channelColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(store.channels) { channel in
                    channelPill(channel)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .onTapGesture {
                            store.send(.channelSelected(channel))
                        }
                }
            }
            .padding(12)
        }
        .background(Asset.Colors.Nighthawk.navy.color.opacity(0.8))
    }

    var channelThread: some View {
        VStack(spacing: 0) {
            if !NighthawkLayout.showsSideBySideChat(windowWidth: windowWidth) {
                channelBar
            }
            Text(L10n.Nighthawk.Chat.publicPlaintextBadge)
                .font(.custom(FontFamily.PulpDisplay.regular.name, size: 11))
                .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color.opacity(0.8))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 4)
            messagesList
            composeBar
        }
    }

    var channelBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                ForEach(store.channels) { channel in
                    channelPill(channel)
                        .onTapGesture {
                            store.send(.channelSelected(channel))
                        }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        .background(Asset.Colors.Nighthawk.navy.color.opacity(0.8))
    }

    func channelPill(_ channel: Chat.State.Channel) -> some View {
        let isSelected = store.selectedChannel == channel
        return HStack(spacing: 4) {
            Text(channel.name)
                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 14))
                .foregroundColor(isSelected ? chatSelectionOnPink : Asset.Colors.Nighthawk.parmaviolet.color)

            if channel.unreadCount > 0 {
                Text("\(channel.unreadCount)")
                    .font(.custom(FontFamily.PulpDisplay.bold.name, size: 11))
                    .foregroundColor(StealthTheme.Colors.onPrimary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(chatSelectionPinkBright)
                    .clipShape(Capsule())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 36)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(isSelected ? chatSelectionPink.opacity(themes.theme.usesCyberpunkChrome ? 0.38 : 1.0) : Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(
                            isSelected ? chatSelectionPinkBright.opacity(0.55) : Asset.Colors.Nighthawk.parmaviolet.color.opacity(0.3),
                            lineWidth: 1
                        )
                )
        )
    }
}

// MARK: - DM Contacts & Header
extension ChatView {
    var dmContactsList: some View {
        VStack(spacing: 0) {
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
                    .background(
                        Capsule().fill(Asset.Colors.Nighthawk.peach.color.opacity(0.15))
                    )
                }

                Button(action: { store.send(.sharePubkeyTapped) }) {
                    HStack(spacing: 6) {
                        Image(systemName: "key.fill")
                            .font(.system(size: 12))
                        Text(L10n.Nighthawk.Chat.shareKey)
                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 13))
                    }
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        Capsule().stroke(Asset.Colors.Nighthawk.parmaviolet.color.opacity(0.3))
                    )
                }

                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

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
                .background(Asset.Colors.Nighthawk.navy.color.opacity(0.5))
            }

            if store.dmContacts.isEmpty {
                VStack(spacing: 16) {
                    Spacer()
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 48))
                        .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color.opacity(0.4))

                    Text(L10n.Nighthawk.Chat.noDmContactsTitle)
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))
                        .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)

                    Text(L10n.Nighthawk.Chat.noDmContactsBody)
                        .multilineTextAlignment(.center)
                        .font(.custom(FontFamily.PulpDisplay.regular.name, size: 13))
                        .foregroundColor(Asset.Colors.Nighthawk.textMuted.color)
                        .padding(.horizontal, 40)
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

    private func resolvedPeerNhid(for contact: DmContact, storedCard: NighthawkContact? = nil) -> String? {
        if let direct = contact.nhId?.trimmingCharacters(in: .whitespacesAndNewlines), !direct.isEmpty {
            return direct
        }
        let card = storedCard ?? NighthawkContactStore.findByNick(contact.contactLabel)
        if let stored = card?.nhId?.trimmingCharacters(in: .whitespacesAndNewlines), !stored.isEmpty {
            return stored
        }
        return nil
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
            Circle()
                .fill(chatSelectionPink.opacity(0.45))
                .frame(width: 44, height: 44)
                .overlay(
                    Text(String(contact.contactLabel.prefix(1)).uppercased())
                        .font(.custom(FontFamily.PulpDisplay.bold.name, size: 18))
                        .foregroundColor(chatSelectionPinkBright)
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
                        .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(chatSelectionPinkBright)
                        .clipShape(Capsule())
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(isSelected ? chatSelectionPink.opacity(themes.theme.usesCyberpunkChrome ? 0.32 : 0.4) : Color.clear)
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
                    Circle()
                        .fill(statusColor)
                        .frame(width: 9, height: 9)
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
                            store.callSasCode.map { "Code \($0) · compare with your contact" }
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
                                    .background(Capsule().fill(StealthTheme.Colors.primary))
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
                                    .background(Capsule().stroke(StealthTheme.Colors.border, lineWidth: 1))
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
                                    .background(Capsule().fill(StealthTheme.Colors.primary))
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
                                .background(Capsule().stroke(StealthTheme.Colors.statusDanger.opacity(0.65), lineWidth: 1))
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
                            .background(Capsule().stroke(StealthTheme.Colors.border, lineWidth: 1))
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
                                .background(Capsule().stroke(StealthTheme.Colors.border, lineWidth: 1))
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
                                .background(Capsule().fill(StealthTheme.Colors.statusDanger))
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
            .background(StealthTheme.Colors.surfaceVariant.opacity(themes.theme.usesCyberpunkChrome ? 0.85 : 1.0))
            .overlay(
                Rectangle()
                    .fill(StealthTheme.Colors.border)
                    .frame(height: 1),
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
        CallVideoStripView(localVideoEnabled: store.callVideoEnabled)
            .frame(height: 176)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(StealthTheme.Colors.surfaceVariant.opacity(themes.theme.usesCyberpunkChrome ? 0.8 : 0.95))
            .overlay(
                Rectangle()
                    .fill(StealthTheme.Colors.border)
                    .frame(height: 1),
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
                        let hasBothNhids = (localNhid?.isEmpty == false) && (peerNhid?.isEmpty == false)

                        Text(contact.contactLabel)
                            .font(.custom(FontFamily.PulpDisplay.bold.name, size: 20))
                            .foregroundColor(StealthTheme.Colors.textHeader)

                        if let peerNhid, !peerNhid.isEmpty {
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

                        VStack(alignment: .leading, spacing: 4) {
                            Text(L10n.Nighthawk.ContactCard.safetyNumber.uppercased())
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 11))
                                .foregroundColor(StealthTheme.Colors.textMuted)
                                .tracking(1.2)
                            if hasBothNhids, let localNhid, let peerNhid {
                                Text(NighthawkContacts.safetyNumber(localNhid: localNhid, peerNhid: peerNhid))
                                    .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 13))
                                    .foregroundColor(StealthTheme.Colors.textHeader)
                                    .textSelection(.enabled)
                            } else {
                                Text(
                                    NighthawkContacts.safetyNumber(
                                        dmPublicKey: contact.theirPublicB58,
                                        walletAddress: card?.walletAddress
                                    )
                                )
                                .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 13))
                                .foregroundColor(StealthTheme.Colors.textHeader)
                                .textSelection(.enabled)
                            }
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

                        Button(role: .destructive) {
                            showContactInfo = false
                            store.send(.deleteDmContactTapped(contact))
                        } label: {
                            Label(L10n.Nighthawk.ContactCard.deleteThread, systemImage: "trash")
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 14))
                                .foregroundColor(StealthTheme.Colors.statusDanger)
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
                let localNhid = (store.myNhid ?? ChatSecureStorage().nhidDisplay)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let hasBothNhids = (localNhid?.isEmpty == false) && (peerNhid?.isEmpty == false)
                let subtitle = peerNhid.map {
                    "\(NighthawkIdentityBridge.shortNhid($0)) · \(L10n.Nighthawk.Chat.e2eEncrypted)"
                } ?? L10n.Nighthawk.Chat.e2eEncrypted

                Circle()
                    .fill(StealthTheme.Colors.primary.opacity(0.2))
                    .frame(width: 32, height: 32)
                    .overlay(
                        Text(String(contact.contactLabel.prefix(1)).uppercased())
                            .font(.custom(FontFamily.PulpDisplay.bold.name, size: 14))
                            .foregroundColor(StealthTheme.Colors.primary)
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(contact.contactLabel)
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 15))
                        .foregroundColor(StealthTheme.Colors.textHeader)
                    Text(subtitle)
                        .font(.custom(FontFamily.PulpDisplay.regular.name, size: 11))
                        .foregroundColor(StealthTheme.Colors.textMuted)
                        .lineLimit(1)
                    if hasBothNhids, let localNhid, let peerNhid {
                        Text(NighthawkContacts.safetyNumber(localNhid: localNhid, peerNhid: peerNhid))
                            .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 9))
                            .foregroundColor(StealthTheme.Colors.textMuted)
                            .lineLimit(2)
                    } else if let card {
                        Text(NighthawkContacts.safetyNumber(dmPublicKey: card.dmPublicKey, walletAddress: card.walletAddress))
                            .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 9))
                            .foregroundColor(StealthTheme.Colors.textMuted)
                            .lineLimit(2)
                    }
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
        .background(StealthTheme.Colors.surfaceVariant.opacity(themes.theme.usesCyberpunkChrome ? 0.8 : 1.0))
        .overlay(
            Rectangle()
                .fill(StealthTheme.Colors.border)
                .frame(height: 1),
            alignment: .bottom
        )
    }
}

// MARK: - Messages, Compose Bar & Pay Sheet
extension ChatView {
    /// Channel or DM catch-up since this connect, including the live DAG poll.
    var chatDagSyncing: Bool {
        dagStreamActive
    }

    var messagesList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 8) {
                    if chatDagSyncing {
                        // Real progress only (DAG samples, loaded history, mesh peers). Until one
                        // moves, the wave runs its startup flight; theme colors as on wallet.
                        FlowSyncWaveView(
                            scannedHeight: Int64((store.messages.count + store.dagSyncCount + store.meshPeerCount) * 8),
                            unifomr: false,
                            statusMessage: store.dagSyncProgress ?? store.connectionState.label,
                            isActive: true,
                            showRates: false
                        )
                        .padding(.horizontal, 8)
                        // Single caption; hard errors hide the wave and show in the header.
                        Text(store.dagSyncProgress ?? store.connectionState.label)
                            .font(.custom(FontFamily.PulpDisplay.regular.name, size: 14))
                            .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 12)
                    }
                    if store.messages.isEmpty {
                        VStack(spacing: 12) {
                            Spacer().frame(height: 60)
                            if store.connectionState.isConnected {
                                Text(L10n.Nighthawk.Chat.noMessages)
                                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 14))
                                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                            } else if chatDagSyncing {
                                Text(store.connectionState.label)
                                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 14))
                                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                                    .lineLimit(1)
                            } else {
                                Text(store.connectionState.label)
                                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 14))
                                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                                    .lineLimit(1)
                            }
                        }
                    } else {
                        ForEach(store.messages) { message in
                            messageBubble(message)
                                .id(message.id)
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.vertical, 8)
            }
            .onChange(of: store.messages.count) {
                if let last = store.messages.last {
                    withAnimation {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
    }

    func nickGutter(_ message: Chat.State.Message) -> some View {
        Text("<\(message.sender)>")
            .font(StealthTheme.Chat.nick)
            .lineLimit(1)
            .truncationMode(.tail)
            .foregroundColor(
                ChatNickColor.foreground(
                    sender: message.sender,
                    isOutgoing: message.isOutgoing,
                    theme: themes.theme
                )
            )
            .frame(width: 80, alignment: .leading)
            .accessibilityLabel(message.sender)
    }

    @ViewBuilder
    func messageBubble(_ message: Chat.State.Message) -> some View {
        if message.failedToDecrypt {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                nickGutter(message)
                Text(L10n.Nighthawk.Chat.couldNotDecrypt)
                    .font(StealthTheme.Chat.message)
                    .lineSpacing(2)
                    .tracking(0)
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
        } else {
            messageContent(message)
        }
    }

    func chatMessageText(_ content: String) -> AttributedString {
        var result = AttributedString()
        var rest = content[...]
        while let range = rest.range(of: #"https?://[^\s<>"']+"#, options: .regularExpression) {
            if range.lowerBound > rest.startIndex {
                result += AttributedString(rest[rest.startIndex..<range.lowerBound])
            }
            var raw = String(rest[range])
            let trailing = raw.reversed().prefix { ".,;)]}>\"'".contains($0) }
            if !trailing.isEmpty {
                raw.removeLast(trailing.count)
            }
            var link = AttributedString(raw)
            if let url = URL(string: raw) {
                link.link = url
                link.underlineStyle = .single
            }
            result += link
            if !trailing.isEmpty {
                result += AttributedString(String(trailing.reversed()))
            }
            rest = rest[range.upperBound...]
        }
        if !rest.isEmpty {
            result += AttributedString(rest)
        }
        return result
    }

    func messageContent(_ message: Chat.State.Message) -> some View {
        HStack(alignment: .top, spacing: 4) {
            nickGutter(message)
            VStack(alignment: .leading, spacing: 3) {
                Text(chatMessageText(message.content))
                    .font(StealthTheme.Chat.message)
                    .lineSpacing(2)
                    .tracking(0)
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                    .tint(Asset.Colors.Nighthawk.peach.color)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .environment(\.openURL, OpenURLAction { url in
                        let raw = url.absoluteString
                        if ChatLinkGuard.isClearnetHttp(raw) {
                            clearnetURL = raw
                            return .handled
                        }
                        return .systemAction
                    })
                .textSelection(.enabled)
                .contextMenu {
                    Button {
                        UIPasteboard.general.setItems(
                            [[UIPasteboard.typeAutomatic: message.content]],
                            options: [
                                .localOnly: true,
                                .expirationDate: Date().addingTimeInterval(60)
                            ]
                        )
                    } label: {
                        Label(L10n.Nighthawk.Chat.copyMessage, systemImage: "doc.on.doc")
                    }
                }

                if let offer = FudUri.find(in: message.content) {
                    Button(L10n.Nighthawk.Chat.queueFile(offer.displayName)) {
                        store.send(.fudOfferTapped(offer.raw, meshOn: mesh.enabled))
                    }
                    .font(.custom(FontFamily.DejaVuSansMono.bold.name, size: 12))
                    .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                    .padding(.vertical, 2)
                }

                if let invoice = PaymentRequestUri.find(in: message.content) {
                    invoiceCard(invoice)
                }

                if let receipt = ChatReceiptCodec.parse(message.content) {
                    receiptCard(ChatReceiptBook.lookup(id: receipt.id) ?? receipt)
                }

                if let link = ChatLinkGuard.firstClearnet(in: message.content) {
                    Button(L10n.Nighthawk.Chat.link) { clearnetURL = link }
                        .font(.custom(FontFamily.DejaVuSansMono.bold.name, size: 12))
                        .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                }

                if let delivery = ChatDeliveryLabel.from(
                    eventId: message.id,
                    isOutgoing: message.isOutgoing,
                    deliveredIds: store.deliveredMessageIds
                ) {
                    HStack(spacing: 8) {
                        Text(delivery.rawValue)
                            .font(StealthTheme.Chat.meta)
                            .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                        if delivery == .failed {
                            Button(L10n.Nighthawk.Chat.retry) {
                                store.send(.retryOutgoing(channel: message.channel, text: message.content))
                            }
                            .font(.custom(FontFamily.DejaVuSansMono.bold.name, size: 11))
                            .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(message.timestamp, style: .time)
                .font(StealthTheme.Chat.meta)
                .foregroundColor(Asset.Colors.Nighthawk.textMuted.color)
                .lineLimit(1)
                .frame(width: 44, alignment: .trailing)
        }
        .padding(.vertical, 2)
    }

    func invoiceCard(_ invoice: PaymentRequestUri.Parsed) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.Nighthawk.Chat.paymentRequest)
                .font(.custom(FontFamily.DejaVuSansMono.bold.name, size: 12))
                .foregroundColor(Asset.Colors.Nighthawk.peach.color)
            if let amount = invoice.amount, !amount.isEmpty {
                Text("\(amount) DRK")
                    .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 13))
                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
            }
            Text(invoice.address)
                .font(StealthTheme.Chat.meta)
                .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                .lineLimit(1)
                .truncationMode(.middle)
            if let memo = invoice.memo, !memo.isEmpty {
                Text(memo)
                    .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 11))
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                    .lineLimit(2)
            }
            Button(L10n.Nighthawk.Chat.pay) {
                store.send(
                    .payInvoiceTapped(
                        address: invoice.address,
                        amount: invoice.amount,
                        memo: invoice.memo
                    )
                )
            }
            .font(.custom(FontFamily.DejaVuSansMono.bold.name, size: 12))
            .foregroundColor(Asset.Colors.Nighthawk.peach.color)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Asset.Colors.Nighthawk.navy.color.opacity(0.55))
        .padding(.leading, 4)
        .padding(.vertical, 2)
    }

    func receiptCard(_ live: ChatReceipt) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.Nighthawk.Chat.paymentPhase(live.phase.rawValue))
                .font(.custom(FontFamily.DejaVuSansMono.bold.name, size: 12))
                .foregroundColor(Asset.Colors.Nighthawk.peach.color)
            Text("\(live.amount) DRK → \(live.address)")
                .font(StealthTheme.Chat.meta)
                .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                .lineLimit(1)
                .truncationMode(.middle)
            if let tx = live.txId, !tx.isEmpty {
                Text(tx)
                    .font(StealthTheme.Chat.meta)
                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Asset.Colors.Nighthawk.navy.color.opacity(0.55))
    }

    var composeBar: some View {
        let canSend = !store.composedMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: 12) {
            Button {
                payAddress = NighthawkContactStore.findByNick(store.selectedDmContact?.contactLabel ?? "")?.walletAddress ?? ""
                showPaySheet = true
            } label: {
                Image(systemName: "banknote")
                    .font(.system(size: 22))
                    .foregroundColor(Asset.Colors.Nighthawk.peach.color)
            }
            .accessibilityLabel(L10n.Nighthawk.Chat.sendOrRequestDrk)
            TextField(L10n.Nighthawk.Chat.messagePlaceholder, text: $store.composedMessage)
                .font(StealthTheme.Chat.message)
                .tracking(0)
                .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 22)
                        .fill(Asset.Colors.Nighthawk.navy.color)
                )
                .onSubmit { store.send(.sendMessage) }

            Button(action: { store.send(.sendMessage) }) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 32))
                    .foregroundColor(
                        canSend
                            ? Asset.Colors.Nighthawk.peach.color
                            : Asset.Colors.Nighthawk.parmaviolet.color.opacity(0.3)
                    )
            }
            .disabled(!canSend)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(chatBackdrop)
    }

    var paySheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                TextField(L10n.Nighthawk.Chat.amountDrkPlaceholder, text: $payAmount)
                    .textFieldStyle(.roundedBorder)
                TextField(L10n.Nighthawk.RequestMoney.memo, text: $payMemo)
                    .textFieldStyle(.roundedBorder)
                TextField(L10n.Nighthawk.Chat.payToAddressPlaceholder, text: $payAddress)
                    .textFieldStyle(.roundedBorder)
                Button(L10n.Nighthawk.WalletTab.actionRequest) {
                    showPaySheet = false
                    store.send(.walletRequest(amount: payAmount, memo: payMemo))
                }
                Button(L10n.General.send) {
                    showPaySheet = false
                    store.send(.walletSend(address: payAddress, amount: payAmount, memo: payMemo, tip: false))
                }
                Button(L10n.Nighthawk.Chat.tip) {
                    showPaySheet = false
                    store.send(.walletSend(address: payAddress, amount: payAmount, memo: payMemo, tip: true))
                }
                Spacer()
            }
            .padding(16)
            .navigationTitle(L10n.Nighthawk.WalletTab.drk)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.General.close) { showPaySheet = false }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Live Video Strip
private struct CallVideoStripView: View {
    let localVideoEnabled: Bool
    @State private var remoteImage: CGImage?
    @State private var previewSession: AVCaptureSession?
    private static let ciContext = CIContext(options: nil)

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.black.opacity(0.75))
                if let remoteImage {
                    Image(decorative: remoteImage, scale: 1.0, orientation: .up)
                        .resizable()
                        .scaledToFill()
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    Text(L10n.Nighthawk.Calls.waitingForVideo)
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
            NhRtcMediaController.shared.onRemoteDecodedFrame = { pixelBuffer in
                let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
                guard let cg = Self.ciContext.createCGImage(ciImage, from: ciImage.extent) else { return }
                DispatchQueue.main.async {
                    remoteImage = cg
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
            NhRtcMediaController.shared.onRemoteDecodedFrame = nil
        }
    }
}

private struct LocalCapturePreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewUIView: UIView {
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
