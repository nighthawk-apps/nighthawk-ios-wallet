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

        // E2E encrypted channels
        public struct EncryptedChannel: Equatable, Identifiable, Codable {
            public let id: String
            public var name: String  // e.g. "#dev"
            public var sharedSecret: String  // base58
            public var topic: String
        }
        public var encryptedChannels: [EncryptedChannel] = []

        // E2E encrypted contacts (DM)
        public struct EncryptedContact: Equatable, Identifiable, Codable {
            public let id: String
            public var nick: String
            public var mySecretKey: String  // base58
            public var theirPublicKey: String  // base58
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
        @Presents public var addChannelDialog: AddChannelDialog.State?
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

        // E2E channels
        case addChannelTapped
        case removeChannel(String)
        case addChannelDialog(PresentationAction<AddChannelDialog.Action>)

        // E2E contacts
        case addContactTapped
        case removeContact(String)
        case syncDmContacts([DmContact])
        case addContactDialog(PresentationAction<AddContactDialog.Action>)
        case contactSaved(State.EncryptedContact)
        case contactSaveFailed

        // DM keys & Contact Invite QR
        case generateDmKeysTapped
        case dmKeysRotated(DmIdentityKeys)
        case dmKeyRotationFailed
        case copyPublicKeyTapped
        case copyNhidTapped
        case copyContactInviteTapped
        case walletAddressLoaded(String?)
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
                var changed = false
                for contact in dmContacts where !state.encryptedContacts.contains(where: {
                    $0.nick.caseInsensitiveCompare(contact.contactLabel) == .orderedSame
                }) {
                    state.encryptedContacts.append(
                        State.EncryptedContact(
                            id: contact.id,
                            nick: contact.contactLabel,
                            mySecretKey: contact.mySecretB58,
                            theirPublicKey: contact.theirPublicB58
                        )
                    )
                    changed = true
                }
                if changed {
                    persistContacts(state.encryptedContacts)
                }
                return .none
            case let .toggleEmbeddedDarkirc(enabled):
                state.useEmbeddedDarkirc = enabled
                userStoredPreferences.setRunEmbeddedDarkirc(enabled)
                return .none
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
                return .run { _ in
                    DarkircDaemonManager.shared.stop()
                }
            case .addChannelTapped:
                state.addChannelDialog = AddChannelDialog.State()
                return .none
            case let .removeChannel(id):
                state.encryptedChannels.removeAll { $0.id == id }
                persistChannels(state.encryptedChannels)
                return .none
            case .addChannelDialog(.presented(.addTapped)):
                if let dialog = state.addChannelDialog {
                    let channel = State.EncryptedChannel(
                        id: UUID().uuidString,
                        name: dialog.channelName,
                        sharedSecret: dialog.sharedSecret,
                        topic: dialog.topic
                    )
                    state.encryptedChannels.append(channel)
                    persistChannels(state.encryptedChannels)
                }
                state.addChannelDialog = nil
                return .none
            case .addChannelDialog(.presented(.cancelTapped)):
                state.addChannelDialog = nil
                return .none
            case .addChannelDialog:
                return .none
            case .addContactTapped:
                var dialog = AddContactDialog.State()
                dialog.mySecretKey = userStoredPreferences.dmSecretKey() ?? ""
                dialog.myPublicKey = userStoredPreferences.dmPublicKey() ?? ""
                state.addContactDialog = dialog
                return .none
            case let .removeContact(id):
                let removed = state.encryptedContacts.first { $0.id == id }
                state.encryptedContacts.removeAll { $0.id == id }
                persistContacts(state.encryptedContacts)
                return .run { _ in
                    if let removed {
                        await DarkircCryptoStore.shared.removeContact(id: removed.id)
                        await DarkircCryptoStore.shared.removeContact(byLabel: removed.nick)
                    }
                }
            case .addContactDialog(.presented(.addTapped)):
                return handleAddContactTapped(&state)
            case .addContactDialog(.presented(.cancelTapped)):
                state.addContactDialog = nil
                return .none
            case .addContactDialog:
                return .none
            case let .contactSaved(contact):
                state.encryptedContacts.removeAll {
                    $0.nick.caseInsensitiveCompare(contact.nick) == .orderedSame
                }
                state.encryptedContacts.append(contact)
                persistContacts(state.encryptedContacts)
                state.addContactDialog = nil
                return .none
            case .contactSaveFailed:
                state.addContactDialog?.isSaving = false
                state.addContactDialog?.errorMessage = L10n.Nighthawk.Chat.NewDm.errorSaveKeychain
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
        .ifLet(\.$addChannelDialog, action: \.addChannelDialog) {
            AddChannelDialog()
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
    struct AddChannelDialog {
        @ObservableState
        public struct State: Equatable {
            public var channelName: String = ""
            public var sharedSecret: String = ""
            public var topic: String = ""
            public init() {}
        }

        public enum Action: BindableAction, Equatable {
            case binding(BindingAction<State>)
            case addTapped
            case generateSecretTapped
            case secretGenerated(String)
            case cancelTapped
        }

        public var body: some ReducerOf<Self> {
            BindingReducer()
            Reduce { state, action in
                switch action {
                case .binding, .addTapped, .cancelTapped:
                    return .none
                case .generateSecretTapped:
                    return .run { send in
                        let keypair = generateDmKeypair()
                        await send(.secretGenerated(keypair.secretB58))
                    }
                case let .secretGenerated(secret):
                    state.sharedSecret = secret
                    return .none
                }
            }
        }
    }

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
                    if let nick = card.nickname, !nick.isEmpty {
                        state.contactNick = nick
                    }
                    if !card.dmPublicKeyB58.isEmpty {
                        state.theirPublicKey = card.dmPublicKeyB58
                    }
                    if let addr = card.walletAddress, !addr.isEmpty {
                        state.walletAddress = addr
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
                    await send(.contactSaveFailed)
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
                    .contactSaved(
                        State.EncryptedContact(
                            id: saved.id,
                            nick: saved.contactLabel,
                            mySecretKey: saved.mySecretB58,
                            theirPublicKey: saved.theirPublicB58
                        )
                    )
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
        state.encryptedChannels = decodeJSON(
            userStoredPreferences.encryptedChannelsJSON(),
            as: [State.EncryptedChannel].self
        ) ?? []
        state.encryptedContacts = decodeJSON(
            userStoredPreferences.encryptedContactsJSON(),
            as: [State.EncryptedContact].self
        ) ?? []
    }

    func savePreferences(from state: State) {
        userStoredPreferences.setRunEmbeddedDarkirc(state.useEmbeddedDarkirc)
        userStoredPreferences.setDarkircDagsCount(state.dagHistoryHours)
        userStoredPreferences.setDarkircFastMode(state.fastSyncMode)
        persistChannels(state.encryptedChannels)
        persistContacts(state.encryptedContacts)
    }

    func persistChannels(_ channels: [State.EncryptedChannel]) {
        userStoredPreferences.setEncryptedChannelsJSON(encodeJSON(channels))
    }

    func persistContacts(_ contacts: [State.EncryptedContact]) {
        userStoredPreferences.setEncryptedContactsJSON(encodeJSON(contacts))
    }

    func encodeJSON<T: Encodable>(_ value: T) -> String? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func decodeJSON<T: Decodable>(_ json: String?, as type: T.Type) -> T? {
        guard let json, let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
