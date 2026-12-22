//
//  NewDmConversationView.swift
//  stealth
//
//  Bottom sheet for adding a Nighthawk contact / starting an encrypted DM.
//
//  Flow:
//  1. Paste a signed nighthawk://card?... URI (or JSON card / base58 DM key)
//  2. Auto-fills contact label, peer DM key, peer nhid1…, capabilities, and verifies Ed25519 signature
//  3. Displays "My Nighthawk Card" immediately with Copy and Share actions
//  4. Tap "Start DM" to save the contact and jump straight into the encrypted thread
//

import ComposableArchitecture
import DarkfiCore
import Generated
import Models
import SwiftUI
import UIComponents
import UserPreferencesStorage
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
        public var theirSignatureVerified: Bool = false
        public var resolvedPeerKey: String = ""
        /// ML-KEM-768 key from a signed card; nil keeps the contact on plain saltbox DMs.
        public var theirPqPublicB64: String?
        public var myPublicKey: String = ""
        public var mySecretKey: String = ""
        public var myNhid: String?
        public var myDmEpoch: UInt64 = 0
        public var myNickname: String = ""
        /// Signed `nighthawk://card` cached by the reducer so SwiftUI redraws never hit Keychain/FFI.
        public var myContactCard: String?
        public var isBusy: Bool = false
        public var showPasteConfirm: Bool = false
        public var copiedNotice: Bool = false
        public var errorMessage: String?

        public var myContactCardUri: String {
            if let card = myContactCard, !card.isEmpty { return card }
            if !myPublicKey.isEmpty {
                return DarkircDmPubkeyParser.formatForSharing(myPublicKey)
            }
            return ""
        }

        public init(initialPeerPublicKey: String? = nil) {
            if let key = initialPeerPublicKey {
                applyPeerInput(key, preferExtractedKeyField: true)
            }
        }

        mutating func applyPeerInput(_ raw: String, preferExtractedKeyField: Bool = false) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                theirPublicKey = raw
                resolvedPeerKey = ""
                theirNhId = nil
                theirDmEpoch = nil
                theirCapabilities = []
                theirSignatureVerified = false
                theirPqPublicB64 = nil
                errorMessage = nil
                return
            }
            if let card = NighthawkIdentityBridge.parseContactCard(trimmed), !card.dmPublicKeyB58.isEmpty {
                theirPublicKey = preferExtractedKeyField ? card.dmPublicKeyB58 : raw
                resolvedPeerKey = card.dmPublicKeyB58
                if contactLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                   let nick = card.nickname, !nick.isEmpty {
                    contactLabel = nick
                }
                theirNhId = card.nhid
                theirDmEpoch = card.dmEpoch
                theirCapabilities = card.capabilities
                theirSignatureVerified = card.signatureVerified
                theirPqPublicB64 = card.pqPublicB64
                errorMessage = nil
            } else {
                theirPublicKey = raw
                resolvedPeerKey = ""
                theirNhId = nil
                theirDmEpoch = nil
                theirCapabilities = []
                theirSignatureVerified = false
                theirPqPublicB64 = nil
                errorMessage = NighthawkIdentityBridge.diagnoseCardError(trimmed)?.message
            }
        }
    }

    public enum Action: BindableAction, Equatable {
        case binding(BindingAction<State>)
        case onAppear
        case generateKeysTapped
        case keysGenerated(secretB58: String, publicB58: String)
        case keyGenerationFailed
        case pasteFromClipboardTapped
        case pasteConfirmed
        case pasteCancelled
        case clearPeerInputTapped
        case copyMyPublicKeyTapped
        case startDmTapped
        case contactSaved(DmContact)
        case saveFailed(String)
        case dismiss
    }

    @Dependency(\.userStoredPreferences) var userStoredPreferences

    /// Where "Start DM" saves the contact; tests pass a store on a throwaway Keychain item.
    let cryptoStore: DarkircCryptoStore

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .binding(\.theirPublicKey):
                let current = state.theirPublicKey
                state.applyPeerInput(current, preferExtractedKeyField: false)
                return .none

            case .binding:
                return .none

            case .onAppear:
                let secure = ChatSecureStorage()
                if let root = secure.nhidRoot,
                   let derived = NighthawkIdentityBridge.deriveNhIdentity(
                       nhidRoot: root,
                       personaIndex: 0,
                       dmEpoch: secure.dmEpoch
                   ),
                   !derived.dmPublicKeyB58.isEmpty,
                   !derived.dmSecretKeyB58.isEmpty {
                    secure.setDerivedDmKeypair(publicKey: derived.dmPublicKeyB58, secretKey: derived.dmSecretKeyB58)
                    state.myNhid = derived.nhid
                    state.myDmEpoch = derived.dmEpoch
                    state.myPublicKey = derived.dmPublicKeyB58
                    state.mySecretKey = derived.dmSecretKeyB58
                    state.myContactCard = Self.signedContactCard(nhidRoot: root, state: state)
                    return .none
                }
                if state.myPublicKey.isEmpty || state.mySecretKey.isEmpty {
                    let storedPub = userStoredPreferences.dmPublicKey() ?? ""
                    let storedSec = userStoredPreferences.dmSecretKey() ?? ""
                    if !storedPub.isEmpty && !storedSec.isEmpty {
                        state.myPublicKey = storedPub
                        state.mySecretKey = storedSec
                        state.myContactCard = Self.signedContactCard(nhidRoot: secure.nhidRoot, state: state)
                        return .none
                    }
                    return .run { send in
                        if let keypair = DarkircContactManager.generateKeypair() {
                            await send(.keysGenerated(secretB58: keypair.secretB58, publicB58: keypair.publicB58))
                        }
                    }
                }
                state.myContactCard = Self.signedContactCard(nhidRoot: secure.nhidRoot, state: state)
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
                userStoredPreferences.setDmSecretKey(secret)
                userStoredPreferences.setDmPublicKey(publicKey)
                state.myContactCard = Self.signedContactCard(nhidRoot: ChatSecureStorage().nhidRoot, state: state)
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
                    state.applyPeerInput(clip, preferExtractedKeyField: false)
                    if state.resolvedPeerKey.isEmpty && state.errorMessage == nil {
                        state.errorMessage = L10n.Nighthawk.Chat.NewDm.errorInvalidClipboard
                    }
                }
                return .none

            case .pasteCancelled:
                state.showPasteConfirm = false
                return .none

            case .clearPeerInputTapped:
                state.applyPeerInput("")
                return .none

            case .copyMyPublicKeyTapped:
                let shareText = state.myContactCardUri
                guard !shareText.isEmpty else { return .none }
                UIPasteboard.general.setItems(
                    [[UIPasteboard.typeAutomatic: shareText]],
                    options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(60)]
                )
                state.copiedNotice = true
                return .none

            case .startDmTapped:
                guard let peer = state.peerForSave() else {
                    state.errorMessage = NighthawkIdentityBridge.diagnoseCardError(state.theirPublicKey)?.message
                        ?? L10n.Nighthawk.Chat.NewDm.errorInvalidClipboard
                    return .none
                }
                let label = state.contactLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !label.isEmpty, !label.hasPrefix("#") else {
                    state.errorMessage = L10n.Nighthawk.Chat.Errors.invalidNickname
                    return .none
                }
                state.isBusy = true
                let existingSecret = state.mySecretKey
                let existingPublic = state.myPublicKey
                let cryptoStore = cryptoStore

                return .run { send in
                    let resolvedSecret: String
                    let resolvedPublic: String
                    if !existingSecret.isEmpty && !existingPublic.isEmpty {
                        resolvedSecret = existingSecret
                        resolvedPublic = existingPublic
                    } else if let keypair = DarkircContactManager.generateKeypair() {
                        resolvedSecret = keypair.secretB58
                        resolvedPublic = keypair.publicB58
                        await send(.keysGenerated(secretB58: keypair.secretB58, publicB58: keypair.publicB58))
                    } else {
                        await send(.saveFailed(L10n.Nighthawk.Chat.NewDm.errorKeygen))
                        return
                    }
                    do {
                        let contact = try await cryptoStore.addContact(
                            contactLabel: label,
                            theirPublicB58: peer.dmPublicKeyB58,
                            mySecretB58: resolvedSecret,
                            myPublicB58: resolvedPublic,
                            pqPublicB64: peer.pqPublicB64,
                            nhId: peer.nhId,
                            dmEpoch: peer.dmEpoch,
                            capabilities: peer.capabilities,
                            signatureVerified: peer.signatureVerified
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

    public init(cryptoStore: DarkircCryptoStore = .shared) {
        self.cryptoStore = cryptoStore
    }
}

extension NewDmConversation {
    static func signedContactCard(nhidRoot: Data?, state: State) -> String? {
        guard let root = nhidRoot, !root.isEmpty, !state.myPublicKey.isEmpty else { return nil }
        let card = NighthawkIdentityBridge.formatContactCard(
            nhidRoot: root,
            nhid: state.myNhid,
            dmPublicKeyB58: state.myPublicKey,
            dmEpoch: state.myDmEpoch,
            nickname: state.myNickname.isEmpty ? nil : state.myNickname,
            capabilities: NighthawkIdentityBridge.defaultCapabilities
        )
        return card.hasPrefix("nighthawk://card?") ? card : nil
    }
}

// MARK: - View

struct NewDmConversationView: View {
    @Bindable var store: StoreOf<NewDmConversation>

    private var canStart: Bool {
        let trimmedLabel = store.contactLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmedLabel.isEmpty &&
            !trimmedLabel.hasPrefix("#") &&
            !store.resolvedPeerKey.isEmpty &&
            store.errorMessage == nil &&
            !store.isBusy
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(L10n.Nighthawk.Chat.NewDm.title)
                        .font(.custom(FontFamily.PulpDisplay.bold.name, size: 22))
                        .foregroundColor(StealthTheme.Colors.textHeader)

                    Text(L10n.Nighthawk.Chat.NewDm.subtitle)
                        .font(.custom(FontFamily.PulpDisplay.regular.name, size: 14))
                        .foregroundColor(StealthTheme.Colors.textMuted)

                    // Peer contact card or DM key
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.Nighthawk.Chat.NewDm.peerPubkeySection)
                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 11))
                            .foregroundColor(StealthTheme.Colors.textMuted)
                            .tracking(1.5)

                        TextField(L10n.Nighthawk.ContactCard.pastePlaceholder, text: $store.theirPublicKey, axis: .vertical)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(StealthTheme.Colors.textHeader)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .lineLimit(3)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(StealthTheme.Colors.surfaceVariant)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(StealthTheme.Colors.border, lineWidth: 1)
                                    )
                            )
                            .disabled(store.isBusy)

                        HStack(spacing: 16) {
                            Button(L10n.Nighthawk.Chat.NewDm.pasteClipboard) {
                                store.send(.pasteFromClipboardTapped)
                            }
                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 13))
                            .foregroundColor(StealthTheme.Colors.primary)

                            if !store.theirPublicKey.isEmpty {
                                Button(L10n.Nighthawk.ContactCard.clear) {
                                    store.send(.clearPeerInputTapped)
                                }
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 13))
                                .foregroundColor(StealthTheme.Colors.textMuted)
                            }
                        }

                        if !store.resolvedPeerKey.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Image(systemName: store.theirSignatureVerified ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                                        .font(.system(size: 13))
                                        .foregroundColor(
                                            store.theirSignatureVerified
                                                ? StealthTheme.Colors.statusSuccess
                                                : StealthTheme.Colors.statusWarning
                                        )
                                    Text(
                                        store.theirSignatureVerified
                                            ? L10n.Nighthawk.Chat.NewDm.signatureVerified
                                            : L10n.Nighthawk.Chat.NewDm.unsignedImport
                                    )
                                    .font(.custom(FontFamily.PulpDisplay.medium.name, size: 12))
                                    .foregroundColor(
                                        store.theirSignatureVerified
                                            ? StealthTheme.Colors.statusSuccess
                                            : StealthTheme.Colors.statusWarning
                                    )
                                }
                                if let peerNhid = store.theirNhId, !peerNhid.isEmpty {
                                    Text(L10n.Nighthawk.ContactCard.peerNighthawkId(NighthawkIdentityBridge.shortNhid(peerNhid)))
                                        .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 11))
                                        .foregroundColor(StealthTheme.Colors.textBody)
                                }
                                Text(L10n.Nighthawk.ContactCard.dmKey("\(store.resolvedPeerKey.prefix(10))…\(store.resolvedPeerKey.suffix(6))"))
                                    .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 11))
                                    .foregroundColor(StealthTheme.Colors.textMuted)
                                if !store.theirCapabilities.isEmpty {
                                    Text(L10n.Nighthawk.ContactCard.capabilitiesList(store.theirCapabilities.joined(separator: " · ")))
                                        .font(.custom(FontFamily.PulpDisplay.regular.name, size: 11))
                                        .foregroundColor(StealthTheme.Colors.textMuted)
                                }
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(StealthTheme.Colors.surfaceVariant.opacity(0.85))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(StealthTheme.Colors.border, lineWidth: 1)
                                    )
                            )
                        }
                    }

                    // Contact label
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.Nighthawk.Chat.NewDm.contactLabelSection)
                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 11))
                            .foregroundColor(StealthTheme.Colors.textMuted)
                            .tracking(1.5)

                        TextField(L10n.Nighthawk.Chat.NewDm.contactLabelPlaceholder, text: $store.contactLabel)
                            .font(.custom(FontFamily.PulpDisplay.regular.name, size: 16))
                            .foregroundColor(StealthTheme.Colors.textHeader)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(StealthTheme.Colors.surfaceVariant)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12)
                                            .stroke(StealthTheme.Colors.border, lineWidth: 1)
                                    )
                            )
                            .disabled(store.isBusy)
                    }

                    if let error = store.errorMessage {
                        Text(error)
                            .font(.custom(FontFamily.PulpDisplay.regular.name, size: 13))
                            .foregroundColor(StealthTheme.Colors.statusDanger)
                    }

                    // Start DM button
                    Button(action: { store.send(.startDmTapped) }) {
                        HStack {
                            if store.isBusy {
                                ProgressView()
                                    .tint(canStart ? StealthTheme.Colors.onPrimary : StealthTheme.Colors.primary)
                            }
                            Text(L10n.Nighthawk.Chat.NewDm.startDm)
                                .font(.custom(FontFamily.PulpDisplay.medium.name, size: 16))
                                .foregroundColor(canStart ? StealthTheme.Colors.onPrimary : StealthTheme.Colors.textMuted)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .frame(minHeight: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 14)
                                .fill(canStart ? StealthTheme.Colors.primary : StealthTheme.Colors.surfaceVariant)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14)
                                        .stroke(canStart ? Color.clear : StealthTheme.Colors.border, lineWidth: 1)
                                )
                        )
                    }
                    .disabled(!canStart)

                    Divider()
                        .overlay(StealthTheme.Colors.border)

                    // My Nighthawk Card (always ready to copy/share)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L10n.Nighthawk.ContactCard.myCard.uppercased())
                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 11))
                            .foregroundColor(StealthTheme.Colors.textMuted)
                            .tracking(1.5)

                        if let myNhid = store.myNhid, !myNhid.isEmpty {
                            Text(L10n.Nighthawk.ContactCard.yourNighthawkId(NighthawkIdentityBridge.shortNhid(myNhid)))
                                .font(.custom(FontFamily.DejaVuSansMono.regular.name, size: 11))
                                .foregroundColor(StealthTheme.Colors.primary)
                        }

                        let myCard = store.myContactCardUri
                        if !myCard.isEmpty {
                            Text(myCard)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(StealthTheme.Colors.textHeader)
                                .lineLimit(3)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(StealthTheme.Colors.surfaceVariant)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8)
                                                .stroke(StealthTheme.Colors.border, lineWidth: 1)
                                        )
                                )

                            HStack(spacing: 12) {
                                Button(action: { store.send(.copyMyPublicKeyTapped) }) {
                                    HStack(spacing: 6) {
                                        Image(systemName: store.copiedNotice ? "checkmark" : "doc.on.doc")
                                            .font(.system(size: 13))
                                        Text(store.copiedNotice ? L10n.Nighthawk.ContactCard.copied : L10n.Nighthawk.ContactCard.copyCard)
                                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 13))
                                    }
                                    .foregroundColor(StealthTheme.Colors.primary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(StealthTheme.Colors.border, lineWidth: 1)
                                    )
                                }

                                ShareLink(item: myCard) {
                                    HStack(spacing: 6) {
                                        Image(systemName: "square.and.arrow.up")
                                            .font(.system(size: 13))
                                        Text(L10n.Nighthawk.ContactCard.share)
                                            .font(.custom(FontFamily.PulpDisplay.medium.name, size: 13))
                                    }
                                    .foregroundColor(StealthTheme.Colors.primary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .stroke(StealthTheme.Colors.border, lineWidth: 1)
                                    )
                                }
                            }
                        } else {
                            Button(action: { store.send(.generateKeysTapped) }) {
                                HStack(spacing: 8) {
                                    Image(systemName: "key.fill")
                                    Text(L10n.Nighthawk.Chat.NewDm.generateKeys)
                                        .font(.custom(FontFamily.PulpDisplay.medium.name, size: 14))
                                }
                                .foregroundColor(StealthTheme.Colors.primary)
                            }
                            .disabled(store.isBusy)
                        }
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .applyNighthawkBackground()
            .nighthawkTopBar(leading: .close, title: L10n.Nighthawk.Chat.newDm) {
                store.send(.dismiss)
            }
            .onAppear {
                store.send(.onAppear)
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

#Preview("Dark") {
    NewDmConversationView(
        store: Store(initialState: NewDmConversation.State()) {
            NewDmConversation()
        }
    )
    .preferredColorScheme(.dark)
}

#Preview("Light") {
    NewDmConversationView(
        store: Store(initialState: NewDmConversation.State()) {
            NewDmConversation()
        }
    )
    .preferredColorScheme(.light)
}

// MARK: - Contact to save

extension NewDmConversation.State {
    /// The peer fields "Start DM" saves.
    struct PeerSave: Equatable {
        var dmPublicKeyB58: String
        var nhId: String?
        var dmEpoch: UInt64?
        var capabilities: [String]
        var pqPublicB64: String?
        var signatureVerified: Bool
    }

    /// Re-parses the current input so a verified card's NHID, epoch, ML-KEM key, and capabilities
    /// are only ever saved with the DM key that card signed.
    func peerForSave() -> PeerSave? {
        let trimmed = theirPublicKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = NighthawkIdentityBridge.parseContactCard(trimmed)
            .flatMap { $0.dmPublicKeyB58.isEmpty ? nil : $0 }
        // A signed card in the field: save exactly what it verified, nothing left over on the sheet.
        if let parsed, parsed.signatureVerified {
            return PeerSave(
                dmPublicKeyB58: parsed.dmPublicKeyB58,
                nhId: parsed.nhid,
                dmEpoch: parsed.dmEpoch,
                capabilities: parsed.capabilities,
                pqPublicB64: parsed.pqPublicB64,
                signatureVerified: true
            )
        }
        guard let key = parsed?.dmPublicKeyB58 ?? (resolvedPeerKey.isEmpty ? nil : resolvedPeerKey) else {
            return nil
        }
        // Scan / deep link: the field holds only the DM key extracted from the card this sheet verified.
        if theirSignatureVerified, !resolvedPeerKey.isEmpty, trimmed == resolvedPeerKey, key == resolvedPeerKey {
            return PeerSave(
                dmPublicKeyB58: key,
                nhId: theirNhId,
                dmEpoch: theirDmEpoch,
                capabilities: theirCapabilities,
                pqPublicB64: theirPqPublicB64,
                signatureVerified: true
            )
        }
        // Anything else (an edited key, an unsigned link, a bare key) imports the DM key only.
        return PeerSave(
            dmPublicKeyB58: key,
            nhId: nil,
            dmEpoch: nil,
            capabilities: ["dm"],
            pqPublicB64: nil,
            signatureVerified: false
        )
    }
}

private extension NighthawkIdentityBridge.CardError {
    var message: String {
        switch self {
        case .notAContact: return L10n.Nighthawk.SettingsTab.ChatSettings.errorInvalidInvite
        case .signatureInvalid: return L10n.Nighthawk.Chat.NewDm.errorSignatureInvalid
        }
    }
}
