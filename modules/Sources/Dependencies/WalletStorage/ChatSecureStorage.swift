//
//  ChatSecureStorage.swift
//  stealth
//
//  Keychain-backed storage for DarkFi chat secrets.
//  Replaces the previous plaintext UserDefaults storage for DM keys
//  and encrypted channel/contact metadata.
//

import Foundation
import KeychainSwift

/// Keychain-backed store for chat-related secrets that must never
/// be stored in plaintext UserDefaults.
///
/// Stored values:
/// - DM Curve25519 secret key
/// - DM Curve25519 public key
/// - Encrypted channels JSON
/// - Encrypted contacts JSON
///
/// All values use `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`
/// protection (via KeychainSwift's `.accessibleWhenUnlockedThisDeviceOnly`)
/// so they do not migrate to new devices or appear in unencrypted backups.
public struct ChatSecureStorage {
    private enum Keys {
        static let dmPublicKey = "darkfi_chat_dm_pubkey"
        static let dmSecretKey = "darkfi_chat_dm_secret"
        static let encryptedChannelsJSON = "darkfi_chat_enc_channels"
        static let encryptedContactsJSON = "darkfi_chat_enc_contacts"
        static let nhidRoot = "darkfi_chat_nhid_root"
        static let nhidDisplay = "darkfi_chat_nhid_display"
        static let dmEpoch = "darkfi_chat_dm_epoch"
        static let nhidWalletBacked = "darkfi_chat_nhid_wallet_backed"
        static let rtcIceServers = "nighthawk_rtc_ice_servers"
    }

    private let keychain: KeychainSwift

    public init() {
        self.init(keyPrefix: "")
    }

    public init(keyPrefix: String) {
        let keychainInstance = KeychainSwift(keyPrefix: keyPrefix)
        // Prevent data from migrating to new devices or appearing
        // in unencrypted iTunes/Finder backups.
        keychainInstance.accessGroup = nil
        keychainInstance.synchronizable = false
        self.keychain = keychainInstance
    }

    // MARK: - DM Public Key

    public var dmPublicKey: String? {
        keychain.get(Keys.dmPublicKey)
    }

    public func setDmPublicKey(_ key: String?) {
        if let key {
            keychain.set(
                key,
                forKey: Keys.dmPublicKey,
                withAccess: .accessibleWhenUnlockedThisDeviceOnly
            )
        } else {
            keychain.delete(Keys.dmPublicKey)
        }
    }

    /// Stores the nhid-derived DM keypair, which contact cards advertise
    /// (matches Android `loadShareKeypair`).
    public func setDerivedDmKeypair(publicKey: String, secretKey: String) {
        guard !publicKey.isEmpty, !secretKey.isEmpty else { return }
        if dmPublicKey != publicKey { setDmPublicKey(publicKey) }
        if dmSecretKey != secretKey { setDmSecretKey(secretKey) }
    }

    // MARK: - DM Secret Key

    public var dmSecretKey: String? {
        keychain.get(Keys.dmSecretKey)
    }

    public func setDmSecretKey(_ key: String?) {
        if let key {
            keychain.set(
                key,
                forKey: Keys.dmSecretKey,
                withAccess: .accessibleWhenUnlockedThisDeviceOnly
            )
        } else {
            keychain.delete(Keys.dmSecretKey)
        }
    }

    // MARK: - Encrypted Channels JSON

    public var encryptedChannelsJSON: String? {
        keychain.get(Keys.encryptedChannelsJSON)
    }

    public func setEncryptedChannelsJSON(_ json: String?) {
        if let json {
            keychain.set(
                json,
                forKey: Keys.encryptedChannelsJSON,
                withAccess: .accessibleWhenUnlockedThisDeviceOnly
            )
        } else {
            keychain.delete(Keys.encryptedChannelsJSON)
        }
    }

    // MARK: - Encrypted Contacts JSON

    public var encryptedContactsJSON: String? {
        keychain.get(Keys.encryptedContactsJSON)
    }

    public func setEncryptedContactsJSON(_ json: String?) {
        if let json {
            keychain.set(
                json,
                forKey: Keys.encryptedContactsJSON,
                withAccess: .accessibleWhenUnlockedThisDeviceOnly
            )
        } else {
            keychain.delete(Keys.encryptedContactsJSON)
        }
    }

    // MARK: - NH Identity (Scheme B)

    public var nhidRoot: Data? {
        keychain.getData(Keys.nhidRoot)
    }

    public func setNhidRoot(_ data: Data?) {
        if let data {
            keychain.set(
                data,
                forKey: Keys.nhidRoot,
                withAccess: .accessibleWhenUnlockedThisDeviceOnly
            )
        } else {
            keychain.delete(Keys.nhidRoot)
        }
    }

    public var nhidDisplay: String? {
        keychain.get(Keys.nhidDisplay)
    }

    public func setNhidDisplay(_ nhid: String?) {
        if let nhid {
            keychain.set(
                nhid,
                forKey: Keys.nhidDisplay,
                withAccess: .accessibleWhenUnlockedThisDeviceOnly
            )
        } else {
            keychain.delete(Keys.nhidDisplay)
        }
    }

    public var dmEpoch: UInt64 {
        keychain.get(Keys.dmEpoch).flatMap { UInt64($0) } ?? 0
    }

    public func setDmEpoch(_ epoch: UInt64) {
        keychain.set(
            String(epoch),
            forKey: Keys.dmEpoch,
            withAccess: .accessibleWhenUnlockedThisDeviceOnly
        )
    }

    public var nhidWalletBacked: Bool {
        keychain.getBool(Keys.nhidWalletBacked) ?? false
    }

    public func setNhidWalletBacked(_ backed: Bool) {
        keychain.set(
            backed,
            forKey: Keys.nhidWalletBacked,
            withAccess: .accessibleWhenUnlockedThisDeviceOnly
        )
    }

    // MARK: - Call relay servers

    public var rtcIceServers: String? {
        keychain.get(Keys.rtcIceServers)
    }

    public func setRtcIceServers(_ value: String?) {
        if let value {
            keychain.set(
                value,
                forKey: Keys.rtcIceServers,
                withAccess: .accessibleWhenUnlockedThisDeviceOnly
            )
        } else {
            keychain.delete(Keys.rtcIceServers)
        }
    }

    // MARK: - Wipe

    /// Removes all chat secrets from the Keychain.
    public func removeAll() {
        keychain.delete(Keys.dmPublicKey)
        keychain.delete(Keys.dmSecretKey)
        keychain.delete(Keys.encryptedChannelsJSON)
        keychain.delete(Keys.encryptedContactsJSON)
        keychain.delete(Keys.nhidRoot)
        keychain.delete(Keys.nhidDisplay)
        keychain.delete(Keys.dmEpoch)
        keychain.delete(Keys.nhidWalletBacked)
        keychain.delete(Keys.rtcIceServers)
    }
}
