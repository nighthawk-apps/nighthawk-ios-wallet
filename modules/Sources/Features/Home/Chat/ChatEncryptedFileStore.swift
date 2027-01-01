//
//  ChatEncryptedFileStore.swift
//  Home
//
//  Encrypts chat JSON payloads on disk using AES-GCM (256-bit) with a
//  Keychain-backed device-only key, and runs disk I/O off the main thread on
//  a dedicated serial queue.
//

import CryptoKit
import Foundation
import Models
import Security

enum ChatEncryptedFileStore {
    private static let keychainService = "com.nighthawkapps.darkfi.chatDiskKey"
    private static let keychainAccount = "chat_disk_aes256_key_v1"

    private static let keyLock = NSLock()
    private static var cachedKey: SymmetricKey?

    static let diskQueue = DispatchQueue(
        label: "com.nighthawkapps.chat.encryptedDisk",
        qos: .utility
    )

    enum LoadOutcome: Equatable {
        case missing
        case unavailable
        case corrupt
        case loaded(Data)
    }

    /// Load decrypted JSON bytes from `encryptedURL`.
    static func load(encryptedURL: URL) -> Data? {
        diskQueue.sync { loadUnlocked(encryptedURL: encryptedURL) }
    }

    /// Distinguishes a missing file, a transient lock/read failure (Keychain or file protection),
    /// confirmed ciphertext corruption (file readable and key available), and decrypted bytes,
    /// serialized on `diskQueue` behind any pending writes.
    static func loadOutcome(encryptedURL: URL) -> LoadOutcome {
        diskQueue.sync {
            guard FileManager.default.fileExists(atPath: encryptedURL.path) else {
                return .missing
            }
            guard let sealedData = try? Data(contentsOf: encryptedURL),
                  let key = loadOrCreateKey() else {
                return .unavailable
            }
            guard let plaintext = decrypt(sealedData, with: key) else {
                return .corrupt
            }
            return .loaded(plaintext)
        }
    }

    /// Moves a confirmed-corrupt encrypted file aside so persistence can recover without
    /// overwriting the original bytes in place. Serialized on `diskQueue`.
    @discardableResult
    static func quarantine(encryptedURL: URL) -> URL? {
        diskQueue.sync {
            let fileManager = FileManager.default
            guard fileManager.fileExists(atPath: encryptedURL.path) else { return nil }
            let quarantineURL = encryptedURL
                .deletingLastPathComponent()
                .appendingPathComponent("\(encryptedURL.lastPathComponent).quarantine-\(UUID().uuidString)")
            do {
                try fileManager.moveItem(at: encryptedURL, to: quarantineURL)
                excludeFromBackupIfNeeded(quarantineURL)
                return quarantineURL
            } catch {
                return nil
            }
        }
    }

    enum Contents: Equatable {
        /// What the file holds. Nil when there is no file, or when it was damaged and is set aside.
        case readable(Data?)
        /// The phone is locked, or the key is not available. Nothing may be written over the file.
        case locked
    }

    /// Reads the file for a store that will write it again. `reads` tells whether the store
    /// understands the contents.
    static func loadOrSetAside(encryptedURL: URL, reads: (Data) -> Bool) -> Contents {
        switch loadOutcome(encryptedURL: encryptedURL) {
        case .missing:
            return .readable(nil)
        case .unavailable:
            return .locked
        case let .loaded(data) where reads(data):
            return .readable(data)
        case .loaded, .corrupt:
            return quarantine(encryptedURL: encryptedURL) == nil ? .locked : .readable(nil)
        }
    }

    /// Overwrites and removes any quarantined copies associated with `encryptedURL`.
    static func removeQuarantined(for encryptedURL: URL) {
        diskQueue.sync {
            let fileManager = FileManager.default
            let dir = encryptedURL.deletingLastPathComponent()
            let prefix = "\(encryptedURL.lastPathComponent).quarantine-"
            guard let items = try? fileManager.contentsOfDirectory(atPath: dir.path) else { return }
            for name in items where name.hasPrefix(prefix) {
                scrubAndRemove(dir.appendingPathComponent(name))
            }
        }
    }

    /// Encrypt and atomically write JSON bytes to `encryptedURL` off the main thread.
    static func saveAsync(_ plaintext: Data, encryptedURL: URL) {
        diskQueue.async { saveUnlocked(plaintext, encryptedURL: encryptedURL) }
    }

    /// Encrypt and write when the caller is already running on `diskQueue` (coalesced history drains).
    static func saveOnDiskQueue(_ plaintext: Data, encryptedURL: URL) {
        dispatchPrecondition(condition: .onQueue(diskQueue))
        saveUnlocked(plaintext, encryptedURL: encryptedURL)
    }

    /// Overwrite and remove an encrypted file.
    static func remove(encryptedURL: URL) {
        diskQueue.sync { scrubAndRemove(encryptedURL) }
    }

    /// Delete the Keychain AES-256 disk key (e.g. full wallet wipe).
    static func clearKey() {
        keyLock.lock()
        defer { keyLock.unlock() }
        cachedKey = nil
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount
        ]
        SecItemDelete(query as CFDictionary)
    }

    // MARK: - Private (diskQueue)

    private static func loadUnlocked(encryptedURL: URL) -> Data? {
        guard let sealedData = try? Data(contentsOf: encryptedURL),
              let key = loadOrCreateKey() else {
            return nil
        }
        return decrypt(sealedData, with: key)
    }

    @discardableResult
    private static func saveUnlocked(_ plaintext: Data, encryptedURL: URL) -> Bool {
        guard let key = loadOrCreateKey(),
              let sealed = encrypt(plaintext, with: key) else {
            return false
        }
        let dir = encryptedURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        excludeFromBackupIfNeeded(dir)
        do {
            try sealed.write(to: encryptedURL, options: [.atomic, .completeFileProtection])
            excludeFromBackupIfNeeded(encryptedURL)
            return true
        } catch {
            return false
        }
    }

    private static func encrypt(_ plaintext: Data, with key: SymmetricKey) -> Data? {
        guard let box = try? AES.GCM.seal(plaintext, using: key) else { return nil }
        return box.combined
    }

    private static func decrypt(_ combined: Data, with key: SymmetricKey) -> Data? {
        guard let box = try? AES.GCM.SealedBox(combined: combined) else { return nil }
        return try? AES.GCM.open(box, using: key)
    }

    private static func loadOrCreateKey() -> SymmetricKey? {
        keyLock.lock()
        defer { keyLock.unlock() }
        if let cachedKey {
            return cachedKey
        }

        let (status, data) = copyMatchingDiskKey()
        guard let keyData = resolveDiskKey(
            status: status,
            data: data,
            randomBytes: randomDiskKeyData,
            upsert: { bytes in
                KeychainGenericPassword.upsert(
                    service: keychainService,
                    account: keychainAccount,
                    data: bytes
                )
            }
        ) else {
            return nil
        }
        let key = SymmetricKey(data: keyData)
        cachedKey = key
        return key
    }

    /// A new key is stored only for `errSecItemNotFound`, and only when the
    /// Keychain write itself returns `errSecSuccess`. Every other status,
    /// including `errSecInteractionNotAllowed` and a short success payload,
    /// leaves the existing item untouched.
    static func resolveDiskKey(
        status: OSStatus,
        data: Data?,
        randomBytes: () -> Data?,
        upsert: (Data) -> OSStatus
    ) -> Data? {
        if status == errSecSuccess, let data, data.count == 32 {
            return data
        }
        guard status == errSecItemNotFound else {
            return nil
        }
        guard let keyData = randomBytes(), keyData.count == 32 else {
            return nil
        }
        guard upsert(keyData) == errSecSuccess else {
            return nil
        }
        return keyData
    }

    private static func copyMatchingDiskKey() -> (OSStatus, Data?) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecReturnData as String: true
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        return (status, item as? Data)
    }

    private static func randomDiskKeyData() -> Data? {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            return nil
        }
        return Data(bytes)
    }

    private static func scrubAndRemove(_ url: URL) {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path) else { return }
        if let attrs = try? fileManager.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? Int, size > 0 {
            let zeros = Data(repeating: 0, count: size)
            try? zeros.write(to: url, options: .atomic)
        }
        try? fileManager.removeItem(at: url)
    }

    /// Sets `isExcludedFromBackup` only when the item is not already excluded.
    /// Atomic writes can replace `chat_history_v1.enc`, so the flag is re-checked after each save.
    static func excludeFromBackupIfNeeded(
        _ url: URL,
        isAlreadyExcluded: (URL) -> Bool = isExcludedFromBackup(_:),
        applyExclusion: (URL) -> Void = markExcludedFromBackup(_:)
    ) {
        guard !isAlreadyExcluded(url) else {
            return
        }
        applyExclusion(url)
    }

    private static func isExcludedFromBackup(_ url: URL) -> Bool {
        var mutable = url
        mutable.removeAllCachedResourceValues()
        return (try? mutable.resourceValues(forKeys: [.isExcludedFromBackupKey]))?
            .isExcludedFromBackup == true
    }

    private static func markExcludedFromBackup(_ url: URL) {
        var mutable = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? mutable.setResourceValues(values)
    }
}
