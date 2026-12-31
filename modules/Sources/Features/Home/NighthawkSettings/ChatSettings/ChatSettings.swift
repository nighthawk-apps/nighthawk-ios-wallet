//
//  ChatSettings.swift
//  stealth
//
//  Chat settings reducer.
//  Manages E2E encryption, DAG sync settings, and embedded darkirc node.
//

import ComposableArchitecture
import DarkfiCore
import Foundation
import Generated
import Models
import Pasteboard
import SDKSynchronizer
import UserPreferencesStorage
import Utils
import WalletStorage

@Reducer
public struct ChatSettings {
    @ObservableState
    public struct State: Equatable {
        // Embedded node settings
        public var useEmbeddedDarkirc: Bool = false
        public var dagHistoryHours: Int = 8
        public var fastSyncMode: Bool = false

        // E2E encrypted contacts (DM)
        // Shown from `DarkircCryptoStore`, which holds the keys.
        public struct EncryptedContact: Equatable, Identifiable {
            public let id: String
            public var nick: String

            init(_ contact: DmContact) {
                id = contact.id
                nick = contact.contactLabel
            }
        }
        public var encryptedContacts: [EncryptedContact] = []

        // DM keypair & contact invite QR
        public var myDmPublicKey: String?
        public var myNhid: String?
        public var dmEpoch: UInt64 = 0
        public var myNickname: String = ""
        public var myWalletAddress: String?
        public var isGeneratingKeys: Bool = false
        public var keyRotationError: String?
        /// Signed `nighthawk://card` with the NHID and ML-KEM keys. The reducer builds it from the
        /// keychain NHID root, so the root itself never enters state.
        public var myContactCard: String?

        public var myContactInviteUri: String? {
            if let card = myContactCard, !card.isEmpty { return card }
            // No NHID root (or a DM key that is not derived from it): share the bare 32-byte DM
            // key, which stock DarkFi/DarkIRC clients import. Never an unsigned contact URI.
            let dmKey = myDmPublicKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !dmKey.isEmpty else { return nil }
            return NighthawkContacts.contactCardUri(dmPublicKey: dmKey)
        }

        // Alerts
        @Presents public var addContactDialog: AddContactDialog.State?

        public init() {}
    }

    public enum Action: BindableAction, Equatable {
        case binding(BindingAction<State>)
        case onAppear

        // Embedded node
        case toggleEmbeddedDarkirc(Bool)
        case setDagHistoryHours(Int)
        case toggleFastSync(Bool)
        case applyAndReconnect

        // E2E contacts
        case addContactTapped
        case removeContact(String)
        case syncDmContacts([DmContact])
        case addContactDialog(PresentationAction<AddContactDialog.Action>)
        case contactSaved(State.EncryptedContact)
        case contactSaveFailed(String)

        // DM keys & Contact Invite QR
        case generateDmKeysTapped
        case dmKeysRotated(DmIdentityKeys)
        case dmKeyRotationFailed
        case copyPublicKeyTapped
        case copyNhidTapped
        case copyContactInviteTapped
        case walletAddressLoaded(String?)
        case delegate(Delegate)

        public enum Delegate: Equatable {
            /// The chat page owns the messages and deletes them with the contact.
            case contactRemoved(id: String)
        }
    }

    @Dependency(\.pasteboard) var pasteboard
    @Dependency(\.sdkSynchronizer) var sdkSynchronizer
    @Dependency(\.userStoredPreferences) var userStoredPreferences

    public var body: some ReducerOf<Self> {
        BindingReducer()

        Reduce { state, action in
            switch action {
            case .binding:
                return .none
            case .onAppear:
                loadPreferences(into: &state)
                state.myNickname = DarkfiChatDefaults.persistentNickname()
                state.myContactCard = Self.signedContactCard(nhidRoot: ChatSecureStorage().nhidRoot, state: state)
                return .run { send in
                    let dmContacts = await DarkircCryptoStore.shared.allContacts()
                    await send(.syncDmContacts(dmContacts))
                    let address = try? await sdkSynchronizer.getAddress()?.stringEncoded
                    await send(.walletAddressLoaded(address))
                }
            case let .syncDmContacts(dmContacts):
                state.encryptedContacts = dmContacts.map(State.EncryptedContact.init)
                // Older versions kept a second copy of the contacts, with their secret keys.
                userStoredPreferences.deleteOldContactsCopy()
                return .none
            case let .toggleEmbeddedDarkirc(enabled):
                state.useEmbeddedDarkirc = enabled
                userStoredPreferences.setRunEmbeddedDarkirc(enabled)
                let generation = DarkircDaemonManager.shared.stopGeneration
                return .run { _ in DarkircDaemonManager.shared.requestRestart(generation: generation) }
            case let .setDagHistoryHours(hours):
                state.dagHistoryHours = min(max(hours, 1), 24)
                userStoredPreferences.setDarkircDagsCount(state.dagHistoryHours)
                return .none
            case let .toggleFastSync(enabled):
                state.fastSyncMode = enabled
                userStoredPreferences.setDarkircFastMode(enabled)
                return .none
            case .applyAndReconnect:
                savePreferences(from: state)
                let generation = DarkircDaemonManager.shared.stopGeneration
                return .run { _ in DarkircDaemonManager.shared.requestRestart(generation: generation) }
            case .addContactTapped:
                var dialog = AddContactDialog.State()
                dialog.mySecretKey = userStoredPreferences.dmSecretKey() ?? ""
                dialog.myPublicKey = userStoredPreferences.dmPublicKey() ?? ""
                state.addContactDialog = dialog
                return .none
            case let .removeContact(id):
                let removed = state.encryptedContacts.first { $0.id == id }
                state.encryptedContacts.removeAll { $0.id == id }
                return .run { send in
                    if let removed {
                        await DarkircCryptoStore.shared.removeContact(id: removed.id)
                        await DarkircCryptoStore.shared.removeContact(byLabel: removed.nick)
                        await ChatOutboxStore.shared.removeAll(channel: removed.nick)
                        await send(.delegate(.contactRemoved(id: removed.id)))
                    }
                }
            case .addContactDialog(.presented(.addTapped)):
                return handleAddContactTapped(&state)
            case .addContactDialog(.presented(.cancelTapped)):
                state.addContactDialog = nil
                return .none
            case .addContactDialog, .delegate:
                return .none
            case let .contactSaved(contact):
                state.encryptedContacts.removeAll {
                    $0.nick.caseInsensitiveCompare(contact.nick) == .orderedSame
                }
                state.encryptedContacts.append(contact)
                state.addContactDialog = nil
                return .none
            case let .contactSaveFailed(message):
                state.addContactDialog?.isSaving = false
                state.addContactDialog?.errorMessage = message
                return .none
            case .generateDmKeysTapped:
                // Rotate to the next DM epoch of the NHID root so the signed card still covers the
                // advertised key. A raw random keypair would silently downgrade the card to unsigned.
                state.isGeneratingKeys = true
                state.keyRotationError = nil
                return .run { send in
                    if let keys = DarkircContactManager.rotateDmKeys() {
                        await send(.dmKeysRotated(keys))
                    } else {
                        await send(.dmKeyRotationFailed)
                    }
                }
            case let .dmKeysRotated(keys):
                state.isGeneratingKeys = false
                state.myDmPublicKey = keys.publicB58
                state.myNhid = keys.nhid
                state.dmEpoch = keys.dmEpoch
                state.myContactCard = Self.signedContactCard(nhidRoot: ChatSecureStorage().nhidRoot, state: state)
                return .none
            case .dmKeyRotationFailed:
                state.isGeneratingKeys = false
                state.keyRotationError = L10n.Nighthawk.SettingsTab.ChatSettings.errorKeyRotation
                return .none
            case .copyPublicKeyTapped:
                if let publicKey = state.myDmPublicKey {
                    pasteboard.setString(RedactableString(publicKey))
                }
                return .none
            case .copyNhidTapped:
                if let nhid = state.myNhid, !nhid.isEmpty {
                    pasteboard.setString(RedactableString(nhid))
                }
                return .none
            case .copyContactInviteTapped:
                if let uri = state.myContactInviteUri {
                    pasteboard.setString(RedactableString(uri))
                }
                return .none
            case let .walletAddressLoaded(address):
                state.myWalletAddress = address
                return .none
            }
        }
        .ifLet(\.$addContactDialog, action: \.addContactDialog) {
            AddContactDialog()
        }
    }

    public init() {}
}

// MARK: - Dialog Reducers
public extension ChatSettings {
    @Reducer
    struct AddContactDialog {
        @ObservableState
        public struct State: Equatable {
            public var inviteUriInput: String = ""
            public var contactNick: String = ""
            public var mySecretKey: String = ""
            public var myPublicKey: String = ""
            public var theirPublicKey: String = ""
            public var walletAddress: String = ""
            /// The address a parsed card put in `walletAddress`; nil once the user edits it.
            var cardWalletAddress: String?
            /// ML-KEM-768 key from a signed card; nil keeps the contact on plain saltbox DMs.
            public var theirPqPublicB64: String?
            public var theirNhId: String?
            public var theirDmEpoch: UInt64?
            public var theirCapabilities: [String] = []
            /// True only while the fields above come from a signed card blackhawk verified for
            /// `theirPublicKey`. Editing the key clears all of them.
            public var theirSignatureVerified: Bool = false
            public var errorMessage: String?
            /// A save is running: a second tap must not start another.
            public var isSaving: Bool = false
            public init() {}

            /// Drops card metadata so it cannot bind to a different, hand-edited key.
            mutating func clearVerifiedCardMetadata() {
                theirPqPublicB64 = nil
                theirNhId = nil
                theirDmEpoch = nil
                theirCapabilities = []
                theirSignatureVerified = false
            }

            /// Drops an address that came from a card, so payments cannot go to that card's owner
            /// under another key. Not part of the function above, which Add also calls.
            mutating func clearCardWalletAddress() {
                guard cardWalletAddress != nil else { return }
                walletAddress = ""
                cardWalletAddress = nil
            }
        }

        public enum Action: BindableAction, Equatable {
            case binding(BindingAction<State>)
            case parseInviteUriTapped
            case generateKeysTapped
            case keysGenerated(secret: String, publicKey: String)
            case addTapped
            case cancelTapped
        }

        public var body: some ReducerOf<Self> {
            BindingReducer()
            Reduce { state, action in
                switch action {
                case .binding(\.theirPublicKey):
                    state.clearVerifiedCardMetadata()
                    state.clearCardWalletAddress()
                    state.errorMessage = nil
                    return .none
                case .binding(\.walletAddress):
                    // A text field can write its value back unchanged. That is not an edit.
                    if state.walletAddress != state.cardWalletAddress {
                        state.cardWalletAddress = nil
                    }
                    state.errorMessage = nil
                    return .none
                case .binding:
                    state.errorMessage = nil
                    return .none
                case .parseInviteUriTapped:
                    let raw = state.inviteUriInput.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard let card = NighthawkIdentityBridge.parseContactCard(raw) else {
                        state.errorMessage = L10n.Nighthawk.SettingsTab.ChatSettings.errorInvalidInvite
                        return .none
                    }
                    state.clearVerifiedCardMetadata()
                    state.clearCardWalletAddress()
                    if let nick = card.nickname, !nick.isEmpty {
                        state.contactNick = nick
                    }
                    if !card.dmPublicKeyB58.isEmpty {
                        state.theirPublicKey = card.dmPublicKeyB58
                    }
                    if let addr = card.walletAddress, !addr.isEmpty {
                        state.walletAddress = addr
                        state.cardWalletAddress = addr
                    }
                    if card.signatureVerified {
                        state.theirNhId = card.nhid
                        state.theirDmEpoch = card.dmEpoch
                        state.theirCapabilities = card.capabilities
                        state.theirPqPublicB64 = card.pqPublicB64
                        state.theirSignatureVerified = true
                    }
                    state.errorMessage = nil
                    return .none
                case .generateKeysTapped:
                    return .run { send in
                        let keypair = generateDmKeypair()
                        await send(.keysGenerated(secret: keypair.secretB58, publicKey: keypair.publicB58))
                    }
                case let .keysGenerated(secret, publicKey):
                    state.mySecretKey = secret
                    state.myPublicKey = publicKey
                    return .none
                case .addTapped, .cancelTapped:
                    return .none
                }
            }
        }
    }
}

// MARK: - Persistence
extension ChatSettings {
    /// The card Chat Settings shares as its QR code and invite: signed, carrying the ML-KEM key that
    /// puts DMs on the post-quantum ratchet, when `nhidRoot` derives the current DM key. `nil`
    /// otherwise, and the invite falls back to the unsigned DM key.
    static func signedContactCard(nhidRoot: Data?, state: State) -> String? {
        guard let root = nhidRoot, !root.isEmpty else { return nil }
        let nick = state.myNickname.trimmingCharacters(in: .whitespacesAndNewlines)
        let card = NighthawkIdentityBridge.formatContactCard(
            nhidRoot: root,
            nhid: state.myNhid,
            dmPublicKeyB58: state.myDmPublicKey ?? "",
            dmEpoch: state.dmEpoch,
            nickname: nick.isEmpty ? nil : nick
        )
        return card.hasPrefix("nighthawk://card?") ? card : nil
    }
}

private extension ChatSettings {
    func handleAddContactTapped(_ state: inout State) -> Effect<Action> {
        guard var dialog = state.addContactDialog else {
            state.addContactDialog = nil
            return .none
        }
        guard !dialog.isSaving else { return .none }
        let nick = dialog.contactNick.trimmingCharacters(in: .whitespacesAndNewlines)
        let mySecret = dialog.mySecretKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let myPublic = dialog.myPublicKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let theirPublic = dialog.theirPublicKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let walletAddr = dialog.walletAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        if !dialog.theirSignatureVerified {
            dialog.clearVerifiedCardMetadata()
        }
        let verified = dialog.theirSignatureVerified

        guard !nick.isEmpty, !nick.hasPrefix("#") else {
            dialog.errorMessage = L10n.Nighthawk.SettingsTab.ChatSettings.errorInvalidNick
            state.addContactDialog = dialog
            return .none
        }

        let hasDmKeys = !mySecret.isEmpty || !theirPublic.isEmpty
        if hasDmKeys {
            guard let secretBytes = Base58.decode(mySecret), secretBytes.count == 32,
                  let publicBytes = Base58.decode(theirPublic), publicBytes.count == 32 else {
                dialog.errorMessage = L10n.Nighthawk.SettingsTab.ChatSettings.errorInvalidDmKeys
                state.addContactDialog = dialog
                return .none
            }
            // List the contact only once it is stored and registered.
            dialog.errorMessage = nil
            dialog.isSaving = true
            state.addContactDialog = dialog
            return .run { send in
                let saved: DmContact
                do {
                    saved = try await DarkircCryptoStore.shared.addContact(
                        contactLabel: nick,
                        theirPublicB58: theirPublic,
                        mySecretB58: mySecret,
                        myPublicB58: myPublic,
                        pqPublicB64: dialog.theirPqPublicB64,
                        nhId: dialog.theirNhId,
                        dmEpoch: dialog.theirDmEpoch,
                        capabilities: dialog.theirCapabilities,
                        signatureVerified: verified
                    )
                } catch {
                    let message = await DarkircCryptoStore.shared.saveErrorMessage(error, label: nick, key: theirPublic)
                    await send(.contactSaveFailed(message))
                    return
                }
                // The store decides what identity the contact keeps (an unsigned re-save of a
                // verified contact keeps its card), so list and link what it returned.
                if !walletAddr.isEmpty {
                    _ = NighthawkContactStore.upsert(
                        NighthawkContact(
                            id: saved.contactLabel.lowercased(),
                            nickname: saved.contactLabel,
                            dmPublicKey: saved.theirPublicB58,
                            walletAddress: walletAddr,
                            ratchetCapable: saved.ratchetCapable,
                            nhId: saved.verifiedNhId,
                            dmEpoch: saved.dmEpoch,
                            capabilities: saved.capabilities
                        )
                    )
                }
                await send(
                    .contactSaved(State.EncryptedContact(saved))
                )
            }
        } else if !walletAddr.isEmpty {
            _ = NighthawkContactStore.upsert(
                NighthawkContact(
                    id: nick.lowercased(),
                    nickname: nick,
                    dmPublicKey: "",
                    walletAddress: walletAddr,
                    nhId: dialog.theirNhId,
                    dmEpoch: dialog.theirDmEpoch,
                    capabilities: dialog.theirCapabilities
                )
            )
            state.addContactDialog = nil
            return .none
        } else {
            dialog.errorMessage = L10n.Nighthawk.SettingsTab.ChatSettings.errorMissingContactData
            state.addContactDialog = dialog
            return .none
        }
    }
    func loadPreferences(into state: inout State) {
        state.useEmbeddedDarkirc = userStoredPreferences.runEmbeddedDarkirc()
        state.dagHistoryHours = userStoredPreferences.darkircDagsCount()
        state.fastSyncMode = userStoredPreferences.darkircFastMode()
        state.myDmPublicKey = userStoredPreferences.dmPublicKey()
        let chatSecure = ChatSecureStorage()
        let nhid = chatSecure.nhidDisplay?.trimmingCharacters(in: .whitespacesAndNewlines)
        state.myNhid = (nhid?.isEmpty == false) ? nhid : nil
        state.dmEpoch = chatSecure.dmEpoch
    }

    func savePreferences(from state: State) {
        userStoredPreferences.setRunEmbeddedDarkirc(state.useEmbeddedDarkirc)
        userStoredPreferences.setDarkircDagsCount(state.dagHistoryHours)
        userStoredPreferences.setDarkircFastMode(state.fastSyncMode)
    }
}
