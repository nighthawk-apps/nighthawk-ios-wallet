//
//  DarkircCryptoStore.swift
//  stealth
//
//  Persists DM contact crypto configs (ChaCha20 keypairs) in the iOS Keychain.
//  Secret keys are NEVER stored in plaintext JSON files on disk.
//

import DarkfiCore
import Foundation
import Models
import Security

// MARK: - DmContact model

/// A DM contact with ChaCha20 keypair crypto configuration.
public struct DmContact: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let contactLabel: String
    public let theirPublicB58: String
    public let mySecretB58: String
    public let myPublicB58: String
    public let createdAt: Date
    /// ML-KEM-768 key from the contact's signed card: post-quantum Double Ratchet DMs.
    /// Nil for a stock DarkIRC contact, whose DMs stay plain saltbox.
    public let pqPublicB64: String?
    public let nhId: String?
    public let dmEpoch: UInt64?
    public let capabilities: [String]
    /// True only when the contact came from a signed card blackhawk verified. Only then does the
    /// NHID mean anything: the safety number and post-quantum badge require it.
    public let signatureVerified: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case contactLabel
        case theirPublicB58
        case mySecretB58
        case myPublicB58
        case createdAt
        case pqPublicB64
        case nhId
        case dmEpoch
        case capabilities
        case signatureVerified
    }

    public init(
        id: String = UUID().uuidString,
        contactLabel: String,
        theirPublicB58: String,
        mySecretB58: String,
        myPublicB58: String,
        createdAt: Date = Date(),
        pqPublicB64: String? = nil,
        nhId: String? = nil,
        dmEpoch: UInt64? = nil,
        capabilities: [String] = [],
        signatureVerified: Bool = false
    ) {
        self.id = id
        self.contactLabel = contactLabel
        self.theirPublicB58 = theirPublicB58
        self.mySecretB58 = mySecretB58
        self.myPublicB58 = myPublicB58
        self.createdAt = createdAt
        // Unverified contacts keep the DM key only: no NHID, epoch, PQ key, or extra capabilities.
        self.signatureVerified = signatureVerified
        self.pqPublicB64 = signatureVerified ? pqPublicB64 : nil
        self.nhId = signatureVerified ? nhId : nil
        self.dmEpoch = signatureVerified ? dmEpoch : nil
        self.capabilities = signatureVerified ? capabilities : capabilities.filter { $0 == "dm" }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        contactLabel = try container.decode(String.self, forKey: .contactLabel)
        theirPublicB58 = try container.decode(String.self, forKey: .theirPublicB58)
        mySecretB58 = try container.decode(String.self, forKey: .mySecretB58)
        myPublicB58 = try container.decode(String.self, forKey: .myPublicB58)
        createdAt = try container.decode(Date.self, forKey: .createdAt)
        let storedPq = try container.decodeIfPresent(String.self, forKey: .pqPublicB64)
        let storedNhId = try container.decodeIfPresent(String.self, forKey: .nhId)
        // Records written before this flag existed: only signed cards ever carried an ML-KEM key.
        let verified = try container.decodeIfPresent(Bool.self, forKey: .signatureVerified)
            ?? (storedPq != nil && storedNhId != nil)
        signatureVerified = verified
        pqPublicB64 = verified ? storedPq : nil
        nhId = verified ? storedNhId : nil
        dmEpoch = verified ? try container.decodeIfPresent(UInt64.self, forKey: .dmEpoch) : nil
        let storedCaps = try container.decodeIfPresent([String].self, forKey: .capabilities) ?? []
        capabilities = verified ? storedCaps : storedCaps.filter { $0 == "dm" }
    }

    /// Only a signed card's ML-KEM key puts a contact on the post-quantum Double Ratchet.
    public var ratchetCapable: Bool { signatureVerified && pqPublicB64 != nil }

    /// The peer NHID, only when a verified signed card vouched for it.
    public var verifiedNhId: String? {
        guard signatureVerified,
              let nhId = nhId?.trimmingCharacters(in: .whitespacesAndNewlines),
              NighthawkIdentityBridge.decodeNhidEd25519PublicKey(nhId) != nil else { return nil }
        return nhId
    }
}

// MARK: - DmConversation metadata

/// Tracks DM conversation state: last message, unread count, etc.
public struct DmConversation: Codable, Equatable, Identifiable, Sendable {
    public let id: String // matches DmContact.id
    public let contactLabel: String
    public var lastMessageText: String?
    public var lastMessageAt: Date?
    public var unreadCount: Int

    public init(
        id: String,
        contactLabel: String,
        lastMessageText: String? = nil,
        lastMessageAt: Date? = nil,
        unreadCount: Int = 0
    ) {
        self.id = id
        self.contactLabel = contactLabel
        self.lastMessageText = lastMessageText
        self.lastMessageAt = lastMessageAt
        self.unreadCount = unreadCount
    }
}

// MARK: - DarkircCryptoStore

/// Manages persistence of DM contacts (Keychain-backed) and conversation metadata.
/// Thread-safe via actor isolation.
public actor DarkircCryptoStore {
    public static let shared = DarkircCryptoStore()

    public static let defaultKeychainService = "com.nighthawkapps.darkfi.dmContacts"
    public static let defaultKeychainAccount = "dm_contacts_v1"

    private var contacts: [DmContact] = []
    private var conversations: [DmConversation] = []
    private var registeredRustLabels: Set<String> = []
    private var loaded = false

    private let customStorageDir: URL?
    private let keychainService: String
    private let keychainAccount: String

    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    public init(
        storageDirectory: URL? = nil,
        keychainService: String = DarkircCryptoStore.defaultKeychainService,
        keychainAccount: String = DarkircCryptoStore.defaultKeychainAccount
    ) {
        self.customStorageDir = storageDirectory
        self.keychainService = keychainService
        self.keychainAccount = keychainAccount
    }

    // MARK: - Contact CRUD

    /// All DM contacts.
    public func allContacts() -> [DmContact] {
        ensureLoaded()
        return contacts
    }

    /// Register every stored DM contact into Rust `DM_CONTACTS` in-memory map
    /// without clearing active Double Ratchet sessions.
    public func registerAllWithRust() {
        ensureLoaded()
        // Exact match: a case-only rename ("Alice" -> "alice") must still drop the old Rust key.
        let activeLabels = Set(contacts.map(\.contactLabel))
        for oldLabel in registeredRustLabels where !activeLabels.contains(oldLabel) {
            unregisterDmContact(nick: oldLabel)
            registeredRustLabels.remove(oldLabel)
        }
        for contact in contacts where registerInRust(contact) {
            registeredRustLabels = registeredRustLabels.filter {
                $0 == contact.contactLabel || $0.caseInsensitiveCompare(contact.contactLabel) != .orderedSame
            }
            registeredRustLabels.insert(contact.contactLabel)
        }
    }

    /// Add a new DM contact. Returns the saved contact.
    /// Throws when the keys are unusable or the Keychain write fails, and leaves the previous contacts in place.
    @discardableResult
    public func addContact(
        contactLabel: String,
        theirPublicB58: String,
        mySecretB58: String,
        myPublicB58: String,
        pqPublicB64: String? = nil,
        nhId: String? = nil,
        dmEpoch: UInt64? = nil,
        capabilities: [String] = [],
        signatureVerified: Bool = false
    ) async throws -> DmContact {
        ensureLoaded()
        guard loaded else {
            throw KeychainWriteError.status(errSecInteractionNotAllowed)
        }
        let cleanLabel = contactLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanLabel.isEmpty, !cleanLabel.hasPrefix("#") else {
            throw KeychainWriteError.status(errSecParam)
        }
        let cleanNhId = nhId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedNhId = (cleanNhId?.isEmpty == false) ? cleanNhId : nil
        let replaced = contacts.first { $0.contactLabel.caseInsensitiveCompare(cleanLabel) == .orderedSame }
        let keyChanged = replaced.map { $0.theirPublicB58 != theirPublicB58 } ?? false
        // Refuse unsigned replacement of a verified contact with a different key: remove it first
        // or re-add from a verified signed card.
        if let replaced, replaced.signatureVerified, !signatureVerified, keyChanged {
            throw KeychainWriteError.status(errSecDuplicateItem)
        }
        try requireCardMayBeSaved(
            nhId: signatureVerified ? resolvedNhId : nil,
            dmEpoch: dmEpoch ?? 0,
            key: theirPublicB58,
            over: replaced
        )
        // An unsigned save (raw key, `contact?` link, settings) of a verified contact with the same
        // DM key only renames it. It must not strip the ML-KEM key while the NHID store keeps the
        // NHID: that would downgrade DMs to plain saltbox under a "verified" safety number.
        let kept = replaced.flatMap { previous in
            !signatureVerified && previous.signatureVerified && previous.theirPublicB58 == theirPublicB58
                ? previous : nil
        }
        // The messages belong to the id, so a contact that changed keys keeps it.
        let contact = DmContact(
            id: replaced?.id ?? UUID().uuidString,
            contactLabel: cleanLabel,
            theirPublicB58: theirPublicB58,
            mySecretB58: mySecretB58,
            myPublicB58: myPublicB58,
            pqPublicB64: kept?.pqPublicB64 ?? pqPublicB64,
            nhId: kept?.nhId ?? resolvedNhId,
            dmEpoch: kept?.dmEpoch ?? dmEpoch,
            capabilities: kept?.capabilities ?? capabilities,
            signatureVerified: kept != nil || signatureVerified
        )
        let previousContacts = contacts
        let previousConversations = conversations
        let removedIds = Set(
            contacts.filter { $0.contactLabel.caseInsensitiveCompare(cleanLabel) == .orderedSame }.map(\.id)
        )
        contacts.removeAll { removedIds.contains($0.id) }
        conversations.removeAll { removedIds.contains($0.id) }
        contacts.append(contact)

        let before = previousConversations.first { $0.id == contact.id }
        let convo = DmConversation(
            id: contact.id,
            contactLabel: contact.contactLabel,
            lastMessageText: before?.lastMessageText,
            lastMessageAt: before?.lastMessageAt,
            unreadCount: before?.unreadCount ?? 0
        )
        conversations.append(convo)

        // Case-only rename: the old label is a distinct Rust registration; drop it first.
        let renamedFrom = replaced.flatMap { $0.contactLabel == cleanLabel ? nil : $0.contactLabel }
        if let renamedFrom {
            unregisterDmContact(nick: renamedFrom)
            registeredRustLabels.remove(renamedFrom)
        }

        guard registerInRust(contact) else {
            contacts = previousContacts
            conversations = previousConversations
            if let replaced, renamedFrom != nil, registerInRust(replaced) {
                registeredRustLabels.insert(replaced.contactLabel)
            }
            throw KeychainWriteError.status(errSecParam)
        }
        registeredRustLabels.insert(contact.contactLabel)
        let status = saveContactsToKeychainStatus()
        guard status == errSecSuccess else {
            contacts = previousContacts
            conversations = previousConversations
            if let replaced {
                if renamedFrom != nil {
                    unregisterDmContact(nick: contact.contactLabel)
                    registeredRustLabels.remove(contact.contactLabel)
                    if registerInRust(replaced) { registeredRustLabels.insert(replaced.contactLabel) }
                } else if !registerInRust(replaced) {
                    registeredRustLabels.remove(contact.contactLabel)
                }
            } else {
                unregisterDmContact(nick: contact.contactLabel)
                registeredRustLabels.remove(contact.contactLabel)
            }
            throw KeychainWriteError.status(status)
        }
        saveConversationsToDisk()
        // The store only carries an existing NHID over when the DM key is unchanged.
        let existing = NighthawkContactStore.findByNick(contact.contactLabel)
        NighthawkContactStore.upsert(
            NighthawkContact(
                id: contact.contactLabel.lowercased(),
                nickname: contact.contactLabel,
                dmPublicKey: theirPublicB58,
                walletAddress: existing?.walletAddress,
                ratchetCapable: contact.ratchetCapable,
                nhId: contact.verifiedNhId,
                dmEpoch: contact.dmEpoch,
                capabilities: contact.capabilities
            )
        )
        if keyChanged {
            await ChatOutboxStore.shared.removeAll(channel: cleanLabel)
        }
        return contact
    }

    /// Remove a contact by ID.
    public func removeContact(id: String) {
        ensureLoaded()
        guard loaded else { return }
        let previousContacts = contacts
        let previousConversations = conversations
        let removed = contacts.first { $0.id == id }
        contacts.removeAll { $0.id == id }
        conversations.removeAll { $0.id == id }
        guard saveContactsToKeychain() else {
            contacts = previousContacts
            conversations = previousConversations
            return
        }
        saveConversationsToDisk()
        if let removed {
            unregisterDmContact(nick: removed.contactLabel)
            registeredRustLabels.remove(removed.contactLabel)
            NighthawkContactStore.remove(nick: removed.contactLabel)
        }
    }

    /// Remove contacts matching label (case-insensitive).
    public func removeContact(byLabel label: String) {
        ensureLoaded()
        guard loaded else { return }
        let normalized = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let removed = contacts.filter { $0.contactLabel.lowercased() == normalized }
        guard !removed.isEmpty else { return }
        let previousContacts = contacts
        let previousConversations = conversations
        let removedIds = Set(removed.map(\.id))
        contacts.removeAll { removedIds.contains($0.id) }
        conversations.removeAll { removedIds.contains($0.id) }
        guard saveContactsToKeychain() else {
            contacts = previousContacts
            conversations = previousConversations
            return
        }
        saveConversationsToDisk()
        for item in removed {
            unregisterDmContact(nick: item.contactLabel)
            registeredRustLabels.remove(item.contactLabel)
            NighthawkContactStore.remove(nick: item.contactLabel)
        }
    }

    /// Wipe all DM contacts, secrets, and conversations (e.g. on wallet delete).
    public func clearAll() {
        contacts = []
        conversations = []
        registeredRustLabels.removeAll()
        loaded = true
        deleteKeychainItem()
        ChatEncryptedFileStore.remove(encryptedURL: conversationsURL())
        ChatEncryptedFileStore.clearKey()
        clearDmContacts()
    }

    /// Find a contact by their public key.
    public func findContact(byTheirPublic publicB58: String) -> DmContact? {
        ensureLoaded()
        return contacts.first { $0.theirPublicB58 == publicB58 }
    }

    /// Find a contact by label.
    public func findContact(byLabel label: String) -> DmContact? {
        ensureLoaded()
        let normalized = label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return contacts.first { $0.contactLabel.lowercased() == normalized }
    }

    // MARK: - Conversation state

    /// All conversations.
    public func allConversations() -> [DmConversation] {
        ensureLoaded()
        return conversations
    }

    /// Update conversation metadata when a new message arrives.
    public func updateConversation(contactId: String, lastMessage: String, at date: Date = Date(), incrementUnread: Bool = true) {
        ensureLoaded()
        if let idx = conversations.firstIndex(where: { $0.id == contactId }) {
            conversations[idx].lastMessageText = lastMessage
            conversations[idx].lastMessageAt = date
            if incrementUnread {
                conversations[idx].unreadCount += 1
            }
        }
        saveConversationsToDisk()
    }

    /// Clear unread count for a conversation.
    public func clearUnread(contactId: String) {
        ensureLoaded()
        if let idx = conversations.firstIndex(where: { $0.id == contactId }) {
            conversations[idx].unreadCount = 0
        }
        saveConversationsToDisk()
    }
}

// MARK: - Persistence & Migration
private extension DarkircCryptoStore {
    /// A signature only proves who made the card, and anyone can sign a card with somebody else's
    /// nickname or key. So a card never takes over the verified contact of another Nighthawk ID,
    /// and an old card never brings back a key its owner has replaced. `nhId` is nil for an unsigned save.
    func requireCardMayBeSaved(nhId: String?, dmEpoch: UInt64, key: String, over replaced: DmContact?) throws {
        guard let nhId else { return }
        let isSamePerson = { (contact: DmContact) in contact.nhId?.caseInsensitiveCompare(nhId) == .orderedSame }
        let takesOver = replaced.map { $0.signatureVerified && !isSamePerson($0) } ?? false
        let conflicts = contacts.contains { known in
            guard known.signatureVerified, known.nhId != nil else { return false }
            let sameKey = known.theirPublicB58 == key
            return isSamePerson(known) ? !sameKey && dmEpoch <= (known.dmEpoch ?? 0) : sameKey
        }
        if takesOver || conflicts { throw KeychainWriteError.status(errSecDuplicateItem) }
    }

    func registerInRust(_ contact: DmContact) -> Bool {
        guard !contact.contactLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let secretBytes = Base58.decode(contact.mySecretB58), secretBytes.count == 32,
              let publicBytes = Base58.decode(contact.theirPublicB58), publicBytes.count == 32 else {
            return false
        }
        do {
            try registerDmContact(
                nick: contact.contactLabel,
                mySecret: secretBytes,
                theirPublic: publicBytes,
                theirPqPublic: try NighthawkIdentityBridge.pqKeyBytes(contact.pqPublicB64)
            )
        } catch {
            return false
        }
        return true
    }

    func ensureLoaded() {
        guard !loaded else { return }

        let (keychainData, status) = readFromKeychainWithStatus()
        if status == errSecInteractionNotAllowed {
            return
        }
        if status == errSecItemNotFound {
            loaded = true
        } else if status == errSecSuccess,
                  let data = keychainData,
                  let decoded = try? decoder.decode([DmContact].self, from: data) {
            contacts = decoded
            loaded = true
        } else {
            return
        }

        if let data = ChatEncryptedFileStore.load(encryptedURL: conversationsURL()) {
            conversations = (try? decoder.decode([DmConversation].self, from: data)) ?? []
        }
    }

    @discardableResult
    func saveContactsToKeychain() -> Bool { saveContactsToKeychainStatus() == errSecSuccess }

    func saveContactsToKeychainStatus() -> OSStatus {
        guard loaded else { return errSecInteractionNotAllowed }
        guard let data = try? encoder.encode(contacts) else { return errSecParam }
        return KeychainGenericPassword.upsert(service: keychainService, account: keychainAccount, data: data)
    }

    func readFromKeychainWithStatus() -> (Data?, OSStatus) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecReturnData as String: true
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        return (status == errSecSuccess ? item as? Data : nil, status)
    }

    func deleteKeychainItem() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
    }

    func saveConversationsToDisk() {
        if let data = try? encoder.encode(conversations) {
            ChatEncryptedFileStore.saveAsync(data, encryptedURL: conversationsURL())
        }
    }

    func conversationsURL() -> URL {
        storageDirectory().appendingPathComponent("dm_conversations.enc")
    }

    func storageDirectory() -> URL {
        if let customStorageDir {
            try? FileManager.default.createDirectory(at: customStorageDir, withIntermediateDirectories: true)
            return customStorageDir
        }
        // swiftlint:disable:next force_unwrapping
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("darkirc", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        var mutableDir = dir
        try? mutableDir.setResourceValues(resourceValues)
        return dir
    }
}
