//
//  NewDmConversationView.swift
//  stealth
//
//  Bottom sheet for creating a new DM conversation.
//  Start a direct conversation from a public key.
//
//  Flow:
//  1. User enters a contact label ("alice")
//  2. User pastes peer's public key (or scans QR)
//  3. User taps "Generate My Keys" to create a ChaCha20 keypair
//  4. User copies their public key to share with peer
//  5. User taps "Start DM" to save the contact and begin chatting
//

import ComposableArchitecture
import DarkfiCore
import Generated
import Models
import SwiftUI
import UIComponents
import WalletStorage

@Reducer
public struct NewDmConversation {
    @ObservableState
    public struct State: Equatable {
        public var contactLabel: String = ""
        public var theirPublicKey: String = ""
        public var theirNhId: String?
        public var theirDmEpoch: UInt64?
        public var theirCapabilities: [String] = []
        public var ratchetCapable: Bool = false
        public var myPublicKey: String = ""
        public var mySecretKey: String = ""
        public var myNhid: String?
        public var myDmEpoch: UInt64 = 0
        public var isBusy: Bool = false
        public var showPasteConfirm: Bool = false
        public var errorMessage: String?

        public init(initialPeerPublicKey: String? = nil) {
            if let key = initialPeerPublicKey {
                if let card = NighthawkIdentityBridge.parseContactCard(key), !card.dmPublicKeyB58.isEmpty {
                    self.theirPublicKey = card.dmPublicKeyB58
                    if let nick = card.nickname, !nick.isEmpty {
                        self.contactLabel = nick
                    }
                    self.theirNhId = card.nhid
                    self.theirDmEpoch = card.dmEpoch
                    self.theirCapabilities = card.capabilities
                    self.ratchetCapable = card.capabilities.contains("dr") || card.ratchetCapable
                } else {
                    self.theirPublicKey = key
                }
            }
        }
    }

    public enum Action: BindableAction, Equatable {
        case binding(BindingAction<State>)
        case generateKeysTapped
        case keysGenerated(secretB58: String, publicB58: String)
        case keyGenerationFailed
        case pasteFromClipboardTapped
        case pasteConfirmed
        case pasteCancelled
        case copyMyPublicKeyTapped
        case startDmTapped
        case contactSaved(DmContact)
        case saveFailed(String)
        case dismiss
    }

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .binding:
                return .none

            case .generateKeysTapped:
                state.isBusy = true
                return .run { send in
                    if let keypair = DarkircContactManager.generateKeypair() {
                        await send(.keysGenerated(secretB58: keypair.secretB58, publicB58: keypair.publicB58))
                    } else {
                        await send(.keyGenerationFailed)
                    }
                }

            case let .keysGenerated(secret, publicKey):
                state.isBusy = false
                state.mySecretKey = secret
                state.myPublicKey = publicKey
                return .none

            case .keyGenerationFailed:
                state.isBusy = false
                state.errorMessage = L10n.Nighthawk.Chat.NewDm.errorKeygen
                return .none

            case .pasteFromClipboardTapped:
                state.showPasteConfirm = true
                return .none

            case .pasteConfirmed:
                state.showPasteConfirm = false
                if let clip = UIPasteboard.general.string {
                    if let card = NighthawkIdentityBridge.parseContactCard(clip), !card.dmPublicKeyB58.isEmpty {
                        state.theirPublicKey = card.dmPublicKeyB58
                        if state.contactLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                           let nick = card.nickname, !nick.isEmpty {
                            state.contactLabel = nick
                        }
                        state.theirNhId = card.nhid
                        state.theirDmEpoch = card.dmEpoch
                        state.theirCapabilities = card.capabilities
                        state.ratchetCapable = card.capabilities.contains("dr") || card.ratchetCapable
                        state.errorMessage = nil
                    } else if let key = DarkircDmPubkeyParser.extractFromText(clip) {
                        state.theirPublicKey = key
                        state.theirNhId = nil
                        state.theirDmEpoch = nil
                        state.theirCapabilities = []
                        state.ratchetCapable = false
                        state.errorMessage = nil
                    } else {
                        // Validate raw paste as base58: must be ≥32 chars and
                        // contain only valid base58 alphabet (no 0, O, I, l).
                        let trimmed = clip.trimmingCharacters(in: .whitespacesAndNewlines)
                        let base58Charset = CharacterSet(
                            charactersIn: "123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz"
                        )
                        let isBase58 = trimmed.count >= 32
                            && trimmed.unicodeScalars.allSatisfy { base58Charset.contains($0) }
                        if isBase58 {
                            state.theirPublicKey = trimmed
                            state.theirNhId = nil
                            state.theirDmEpoch = nil
                            state.theirCapabilities = []
                            state.errorMessage = nil
                        } else {
                            state.errorMessage = L10n.Nighthawk.Chat.NewDm.errorInvalidClipboard
                        }
                    }
                }
                return .none

            case .pasteCancelled:
                state.showPasteConfirm = false
                return .none

            case .copyMyPublicKeyTapped:
                let cardUri = NighthawkIdentityBridge.formatContactCard(
                    nhidRoot: ChatSecureStorage().nhidRoot,
                    nhid: state.myNhid,
                    dmPublicKeyB58: state.myPublicKey,
                    dmEpoch: state.myDmEpoch,
                    nickname: nil,
                    capabilities: NighthawkIdentityBridge.defaultCapabilities
                )
                let shareText = cardUri.isEmpty
                    ? DarkircDmPubkeyParser.formatForSharing(state.myPublicKey)
                    : cardUri
                UIPasteboard.general.setItems(
                    [[UIPasteboard.typeAutomatic: shareText]],
                    options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(60)]
                )
                return .none

            case .startDmTapped:
                state.isBusy = true
                let parsedCard = NighthawkIdentityBridge.parseContactCard(state.theirPublicKey)
                let label = state.contactLabel
                let theirPub = parsedCard
                    .flatMap { $0.dmPublicKeyB58.isEmpty ? nil : $0.dmPublicKeyB58 }
                    ?? state.theirPublicKey
                let ratchetCapable = parsedCard.map { $0.capabilities.contains("dr") || $0.ratchetCapable }
                    ?? state.ratchetCapable
                let theirNhId = parsedCard?.nhid ?? state.theirNhId
                let theirDmEpoch = parsedCard?.dmEpoch ?? state.theirDmEpoch
                let theirCapabilities = (parsedCard?.capabilities.isEmpty == false)
                    ? (parsedCard?.capabilities ?? [])
                    : state.theirCapabilities
                let mySecret = state.mySecretKey
                let myPublic = state.myPublicKey

                return .run { send in
                    do {
                        let contact = try await DarkircCryptoStore.shared.addContact(
                            contactLabel: label,
                            theirPublicB58: theirPub,
                            mySecretB58: mySecret,
                            myPublicB58: myPublic,
                            ratchetCapable: ratchetCapable,
                            nhId: theirNhId,
                            dmEpoch: theirDmEpoch,
                            capabilities: theirCapabilities
                        )
                        await send(.contactSaved(contact))
                    } catch {
                        await send(.saveFailed(L10n.Nighthawk.Chat.NewDm.errorSaveKeychain))
                    }
                }

            case .contactSaved:
                state.isBusy = false
                return .send(.dismiss)

            case let .saveFailed(message):
                state.isBusy = false
                state.errorMessage = message
                return .none

            case .dismiss:
                return .none
            }
        }
    }

    public init() {}
}

// MARK: - View

struct NewDmConversationView: View {
    @Bindable var store: StoreOf<NewDmConversation>

    private var canStart: Bool {
        !store.contactLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !store.theirPublicKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !store.mySecretKey.isEmpty &&
            !store.isBusy
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Title
                    Text(L10n.Nighthawk.Chat.NewDm.title)
                        .font(.custom(FontFamily.PulpDisplay.bold.name, size: 22))
                        .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)

                    Text(L10n.Nighthawk.Chat.NewDm.subtitle)
                        .font(.custom(FontFamily.PulpDisplay.regular.name, size: 14))
                        .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)

                    // Contact label
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.Nighthawk.Chat.NewDm.contactLabelSection)
                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 11))
                            .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                            .tracking(1.5)

                        TextField(L10n.Nighthawk.Chat.NewDm.contactLabelPlaceholder, text: $store.contactLabel)
                            .font(.custom(FontFamily.PulpDisplay.regular.name, size: 16))
                            .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Asset.Colors.Nighthawk.navy.color)
                            )
                            .disabled(store.isBusy)
                    }

                    // Peer public key
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.Nighthawk.Chat.NewDm.peerPubkeySection)
                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 11))
                            .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                            .tracking(1.5)

                        TextField(L10n.Nighthawk.Chat.NewDm.peerPubkeyPlaceholder, text: $store.theirPublicKey, axis: .vertical)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                            .lineLimit(3)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Asset.Colors.Nighthawk.navy.color)
                            )
                            .disabled(store.isBusy)

                        Button(L10n.Nighthawk.Chat.NewDm.pasteClipboard) {
                            store.send(.pasteFromClipboardTapped)
                        }
                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 13))
                        .foregroundColor(Asset.Colors.Nighthawk.peach.color)

                        if let peerNhid = store.theirNhId, !peerNhid.isEmpty {
                            Text("Peer ID: \(NighthawkIdentityBridge.shortNhid(peerNhid))")
                                .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 11))
                                .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                        }
                    }

                    // Generate my keys
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.Nighthawk.Chat.NewDm.myKeypairSection)
                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 11))
                            .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                            .tracking(1.5)

                        if let myNhid = store.myNhid, !myNhid.isEmpty {
                            Text("Your Nighthawk ID: \(NighthawkIdentityBridge.shortNhid(myNhid))")
                                .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 11))
                                .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)
                        }

                        if store.myPublicKey.isEmpty {
                            Button(action: { store.send(.generateKeysTapped) }) {
                                HStack(spacing: 8) {
                                    if store.isBusy {
                                        ProgressView()
                                            .tint(Asset.Colors.Nighthawk.peach.color)
                                    }
                                    Image(systemName: "key.fill")
                                        .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                                    Text(L10n.Nighthawk.Chat.NewDm.generateKeys)
                                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 15))
                                        .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                                }
                                .padding(.horizontal, 20)
                                .padding(.vertical, 12)
                                .frame(minHeight: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(Asset.Colors.Nighthawk.peach.color.opacity(0.3))
                                )
                            }
                            .disabled(store.isBusy)
                        } else {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(L10n.Nighthawk.Chat.NewDm.myPublicKeyLabel)
                                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 13))
                                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color)

                                Text(store.myPublicKey)
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundColor(Asset.Colors.Nighthawk.textHeader.color)
                                    .padding(12)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(Asset.Colors.Nighthawk.navy.color)
                                    )

                                Button(action: { store.send(.copyMyPublicKeyTapped) }) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "doc.on.doc")
                                            .font(.system(size: 13))
                                        Text(L10n.Nighthawk.Chat.NewDm.copyToShare)
                                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 13))
                                    }
                                    .foregroundColor(Asset.Colors.Nighthawk.peach.color)
                                }

                                Text(L10n.Nighthawk.Chat.NewDm.shareKeyHint)
                                    .font(.custom(FontFamily.PulpDisplay.regular.name, size: 12))
                                    .foregroundColor(Asset.Colors.Nighthawk.parmaviolet.color.opacity(0.7))
                            }
                        }
                    }

                    // Error message
                    if let error = store.errorMessage {
                        Text(error)
                            .font(.custom(FontFamily.PulpDisplay.regular.name, size: 13))
                            .foregroundColor(StealthTheme.Colors.statusDanger)
                    }

                    Spacer().frame(height: 8)

                    // Start DM button
                    Button(action: { store.send(.startDmTapped) }) {
                        HStack {
                            if store.isBusy {
                                ProgressView()
                                    .tint(canStart ? StealthTheme.Colors.onPrimary : Asset.Colors.Nighthawk.peach.color)
                            }
                            Text(L10n.Nighthawk.Chat.NewDm.startDm)
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))
                                .foregroundColor(canStart ? StealthTheme.Colors.onPrimary : Asset.Colors.Nighthawk.parmaviolet.color)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .frame(minHeight: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(canStart ? StealthTheme.Colors.primary : Asset.Colors.Nighthawk.navy.color)
                        )
                    }
                    .disabled(!canStart)
                }
                .padding(20)
            }
            .applyNighthawkBackground()
            .nighthawkTopBar(leading: .close, title: L10n.Nighthawk.Chat.newDm) {
                store.send(.dismiss)
            }
        }
        .alert(L10n.Nighthawk.Chat.NewDm.pasteAlertTitle, isPresented: $store.showPasteConfirm) {
            Button(L10n.Nighthawk.Chat.NewDm.pasteAction, action: { store.send(.pasteConfirmed) })
            Button(L10n.General.cancel, role: .cancel, action: { store.send(.pasteCancelled) })
        } message: {
            Text(L10n.Nighthawk.Chat.NewDm.pasteAlertMessage)
        }
    }
}
