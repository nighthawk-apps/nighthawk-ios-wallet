import Foundation
import Security

/// Chat identity + DM public key + wallet address. DM secrets stay in DarkircCryptoStore.
/// This record is Keychain-backed (`WhenUnlockedThisDeviceOnly`, not synced).
public enum NighthawkContactStore {
    public static let keychainService = "com.nighthawkapps.darkfi.nighthawkContacts"
    public static let keychainAccount = "nighthawk_contacts_v1"
    public static let maxEntries = 200

    public static func load() -> [NighthawkContact] { loadForChange() ?? [] }

    /// Nil when there are contacts that cannot be read now, for example while the phone is locked.
    /// A save would then replace them all with the new one.
    private static func loadForChange() -> [NighthawkContact]? {
        let (data, status) = readFromKeychain()
        return decode(data, status: status)
    }

    static func decode(_ data: Data?, status: OSStatus) -> [NighthawkContact]? {
        if status == errSecItemNotFound { return [] }
        guard status == errSecSuccess, let data,
              let decoded = try? JSONDecoder().decode([Stored].self, from: data) else { return nil }
        return decoded.map(\.contact).filter {
            let hasNick = !$0.nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasDm = !$0.dmPublicKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let hasWallet = !($0.walletAddress?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            let hasNhId = !($0.nhId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            return hasDm || hasWallet || hasNhId || hasNick && (hasDm || hasWallet || hasNhId)
        }
    }

    public static func find(id: String) -> NighthawkContact? {
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        return load().first { $0.id == lower || $0.id == trimmed }
    }

    public static func findByNick(_ nick: String) -> NighthawkContact? {
        let lower = nick.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return nil }
        return load().first { $0.id == lower || $0.nickname.lowercased() == lower }
    }

    public static func findByWalletAddress(_ address: String) -> NighthawkContact? {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return load().first { $0.walletAddress == trimmed }
    }

    public static func findByNhId(_ nhId: String) -> NighthawkContact? {
        let trimmed = nhId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return load().first { $0.nhId == trimmed }
    }

    @discardableResult
    public static func upsert(_ contact: NighthawkContact, syncAddressBook: Bool = true) -> [NighthawkContact] {
        let nick = contact.nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        let dmKey = contact.dmPublicKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let addr = contact.walletAddress?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanAddr = (addr?.isEmpty == false) ? addr : nil
        let nhId = contact.nhId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNhId = (nhId?.isEmpty == false) ? nhId : nil
        guard !dmKey.isEmpty || cleanAddr != nil || cleanNhId != nil, let saved = loadForChange() else { return load() }

        // Identity fields (NHID, epoch, capabilities, ratchet) carry over only from a record with
        // the same DM key. A new key under an existing nickname must not inherit a verified NHID,
        // or the old safety number would vouch for a key it never signed.
        let sameKey: (NighthawkContact?) -> NighthawkContact? = { existing in
            existing.flatMap { dmKey.isEmpty || $0.dmPublicKey == dmKey ? $0 : nil }
        }
        let existingByAddr = sameKey(cleanAddr.flatMap { findByWalletAddress($0) })
        let existingByNhId = sameKey(cleanNhId.flatMap { findByNhId($0) })
        let existingByNick = sameKey(nick.isEmpty ? nil : findByNick(nick))
        let resolvedNick = !nick.isEmpty
            ? nick
            : (existingByNhId?.nickname ?? existingByAddr?.nickname ?? cleanAddr ?? cleanNhId ?? "")
        let resolvedDm = !dmKey.isEmpty
            ? dmKey
            : (existingByNick?.dmPublicKey ?? existingByNhId?.dmPublicKey ?? existingByAddr?.dmPublicKey ?? "")
        let resolvedAddr = cleanAddr ?? existingByNick?.walletAddress ?? existingByNhId?.walletAddress
        let resolvedNhId = cleanNhId ?? existingByNick?.nhId ?? existingByAddr?.nhId
        let resolvedEpoch = contact.dmEpoch
            ?? existingByNhId?.dmEpoch
            ?? existingByNick?.dmEpoch
            ?? existingByAddr?.dmEpoch
        let resolvedCapabilities = !contact.capabilities.isEmpty
            ? contact.capabilities
            : (existingByNhId?.capabilities ?? existingByNick?.capabilities ?? existingByAddr?.capabilities ?? [])
        let resolvedRatchet = contact.ratchetCapable
            || (existingByNhId?.ratchetCapable ?? false)
            || (existingByNick?.ratchetCapable ?? false)
            || (existingByAddr?.ratchetCapable ?? false)
        let resolvedVerified = contact.signatureVerified
            || (existingByNhId?.signatureVerified ?? false)
            || (existingByNick?.signatureVerified ?? false)
            || (existingByAddr?.signatureVerified ?? false)
        let id = !resolvedNick.isEmpty
            ? resolvedNick.lowercased()
            : (resolvedAddr ?? resolvedNhId ?? resolvedDm)

        var next = saved.filter {
            $0.id != id
                && (resolvedAddr == nil || $0.walletAddress != resolvedAddr)
                && (resolvedNhId == nil || $0.nhId != resolvedNhId)
        }
        next.insert(
            NighthawkContact(
                id: id,
                nickname: resolvedNick,
                dmPublicKey: resolvedDm,
                walletAddress: resolvedAddr,
                ratchetCapable: resolvedRatchet,
                nhId: resolvedNhId,
                dmEpoch: resolvedEpoch,
                capabilities: resolvedCapabilities,
                signatureVerified: resolvedVerified
            ),
            at: 0
        )
        next = Array(next.prefix(maxEntries))
        guard save(next) else { return load() }
        if syncAddressBook, let resolvedAddr, !resolvedNick.isEmpty {
            _ = DeviceAddressBook.upsert(label: resolvedNick, address: resolvedAddr, syncContacts: false)
        }
        return next
    }

    public static func remove(nick: String) {
        let id = nick.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard let saved = loadForChange() else { return }
        save(saved.filter { $0.id != id })
    }

    public static func removeAll() {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
    }

    private struct Stored: Codable {
        var id: String
        var nickname: String
        var dmPublicKey: String
        var walletAddress: String?
        var ratchetCapable: Bool
        var nhId: String?
        var dmEpoch: UInt64?
        var capabilities: [String]
        var signatureVerified: Bool

        var contact: NighthawkContact {
            NighthawkContact(
                id: id,
                nickname: nickname,
                dmPublicKey: dmPublicKey,
                walletAddress: walletAddress,
                ratchetCapable: ratchetCapable,
                nhId: nhId,
                dmEpoch: dmEpoch,
                capabilities: capabilities,
                signatureVerified: signatureVerified
            )
        }

        init(_ contact: NighthawkContact) {
            id = contact.id
            nickname = contact.nickname
            dmPublicKey = contact.dmPublicKey
            walletAddress = contact.walletAddress
            ratchetCapable = contact.ratchetCapable
            nhId = contact.nhId
            dmEpoch = contact.dmEpoch
            capabilities = contact.capabilities
            signatureVerified = contact.signatureVerified
        }

        enum CodingKeys: String, CodingKey {
            case id, nickname, dmPublicKey, walletAddress, ratchetCapable, nhId, dmEpoch, capabilities, signatureVerified
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(String.self, forKey: .id)
            nickname = try container.decode(String.self, forKey: .nickname)
            dmPublicKey = try container.decode(String.self, forKey: .dmPublicKey)
            walletAddress = try container.decodeIfPresent(String.self, forKey: .walletAddress)
            ratchetCapable = try container.decodeIfPresent(Bool.self, forKey: .ratchetCapable) ?? false
            nhId = try container.decodeIfPresent(String.self, forKey: .nhId)
            dmEpoch = try container.decodeIfPresent(UInt64.self, forKey: .dmEpoch)
            capabilities = try container.decodeIfPresent([String].self, forKey: .capabilities) ?? []
            signatureVerified = try container.decodeIfPresent(Bool.self, forKey: .signatureVerified) ?? false
        }
    }

    @discardableResult
    private static func save(_ contacts: [NighthawkContact]) -> Bool {
        let stored = contacts.map(Stored.init)
        guard let data = try? JSONEncoder().encode(stored) else { return false }
        return KeychainGenericPassword.upsert(
            service: keychainService,
            account: keychainAccount,
            data: data
        ) == errSecSuccess
    }

    private static func readFromKeychain() -> (Data?, OSStatus) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecReturnData as String: true
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        return (item as? Data, status)
    }
}
