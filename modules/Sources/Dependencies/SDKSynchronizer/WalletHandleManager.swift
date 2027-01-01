//
//  WalletHandleManager.swift
//  SDKSynchronizer
//
//  Thread-safe owner of the native DarkFi wallet handle and synchronizer state stream.
//

import Combine
import DarkfiCore
import Foundation
import Models
import UserPreferencesStorage
import Utils
import WalletStorage

public enum WalletSyncPrivacy {
    public static let unifOmrV4Key = "nighthawk.unifOmrV4"
    private static let legacyStrictOmrKey = "nighthawk.strictOmrOnly"

    public static func purgeLegacyKey(defaults: UserDefaults = .standard) {
        if defaults.object(forKey: legacyStrictOmrKey) != nil {
            defaults.removeObject(forKey: legacyStrictOmrKey)
        }
    }

    public static var unifOmrV4Enabled: Bool {
        unifOmrV4Enabled(defaults: .standard)
    }

    public static func unifOmrV4Enabled(defaults: UserDefaults) -> Bool {
        purgeLegacyKey(defaults: defaults)
        guard defaults.object(forKey: unifOmrV4Key) != nil else {
            return false
        }
        return defaults.bool(forKey: unifOmrV4Key)
    }

    public static func setUnifomrV4Enabled(_ enabled: Bool, defaults: UserDefaults = .standard) {
        purgeLegacyKey(defaults: defaults)
        defaults.set(enabled, forKey: unifOmrV4Key)
        if defaults === UserDefaults.standard {
            WalletHandleManager.shared.handle?.setUnifomrV4Enabled(enabled: enabled)
            WalletHandleManager.shared.handle?.syncNow()
        }
    }
}

/// Singleton manager for the DarkFi wallet handle.
/// The handle is created once during wallet preparation and reused.
public final class WalletHandleManager: @unchecked Sendable {
    static let shared = WalletHandleManager()

    /// Default testnet lightwalletd (Cloudflare Tunnel, port 443).
    static let defaultDarkfidEndpoint = "https://testnet.lightwalletd.com"

    private let lock = NSLock()
    private let stateLock = NSLock()
    private var _handle: DarkfiWalletHandle?
    private var lastPreparedSeed: [UInt8]?
    private var lastPreparedBirthday: BlockHeight = 0
    /// Last address derived with New Address. Survives primary-address reloads.
    private var _pinnedReceiveAddress: String?
    private var pinDefaults = UserDefaults.standard

    private init() {
        _pinnedReceiveAddress = PinnedReceiveAddressStore.load(defaults: pinDefaults)
    }

    private let stateSubject = CurrentValueSubject<SynchronizerState, Never>(.zero)
    /// Polls Rust background-sync snapshots so UI balance/height update while synced.
    private var pollTimer: DispatchSourceTimer?
    private let pollQueue = DispatchQueue(label: "com.nighthawkapps.wallet.poll")

    var handle: DarkfiWalletHandle? {
        lock.lock()
        defer { lock.unlock() }
        return _handle
    }

    func pinReceiveAddress(_ address: String) {
        guard let trimmed = ReceiveAddressResolution.normalized(address) else { return }
        lock.lock()
        _pinnedReceiveAddress = trimmed
        PinnedReceiveAddressStore.save(trimmed, defaults: pinDefaults)
        lock.unlock()
    }

    func pinnedReceiveAddress() -> String? {
        lock.lock()
        defer { lock.unlock() }
        if let current = ReceiveAddressResolution.normalized(_pinnedReceiveAddress) {
            return current
        }
        let stored = PinnedReceiveAddressStore.load(defaults: pinDefaults)
        _pinnedReceiveAddress = stored
        return stored
    }

    func clearPinnedReceiveAddress() {
        lock.lock()
        _pinnedReceiveAddress = nil
        PinnedReceiveAddressStore.clear(defaults: pinDefaults)
        lock.unlock()
    }

    /// Test seam: isolate pin persistence from `UserDefaults.standard`.
    func replacePinnedReceiveAddressStorageForTesting(_ defaults: UserDefaults) {
        lock.lock()
        pinDefaults = defaults
        _pinnedReceiveAddress = PinnedReceiveAddressStore.load(defaults: defaults)
        lock.unlock()
    }

    /// Drop process memory the way a kill does. Storage is left intact.
    func discardInMemoryPinnedReceiveAddressForTesting() {
        lock.lock()
        _pinnedReceiveAddress = nil
        lock.unlock()
    }

    func currentReceiveAddress(primary: String?) -> String? {
        ReceiveAddressResolution.current(pinned: pinnedReceiveAddress(), primary: primary)
    }

    var stateStream: AnyPublisher<SynchronizerState, Never> {
        stateSubject.eraseToAnyPublisher()
    }

    var latestState: SynchronizerState {
        stateLock.lock()
        defer { stateLock.unlock() }
        return stateSubject.value
    }

    /// Live retrieval/encryption path reported by the Rust sync engine.
    var activeSyncMethod: DarkfiSyncMethod {
        guard let handle = self.handle else { return .unknown }
        return DarkfiSyncMethod(handle.lightSyncSnapshot().syncMethod)
    }

    func updateState(_ state: SynchronizerState) {
        stateLock.lock()
        stateSubject.send(state)
        stateLock.unlock()
    }

    func mutateState(_ transform: (inout SynchronizerState) -> Void) {
        stateLock.lock()
        var next = stateSubject.value
        transform(&next)
        stateSubject.send(next)
        stateLock.unlock()
    }

    func startPolling() {
        lock.lock()
        defer { lock.unlock() }
        guard pollTimer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: pollQueue)
        timer.schedule(deadline: .now() + 2, repeating: 2)
        timer.setEventHandler { [weak self] in
            self?.pollBackgroundSync()
        }
        pollTimer = timer
        timer.resume()
    }

    func stopPolling() {
        lock.lock()
        defer { lock.unlock() }
        pollTimer?.cancel()
        pollTimer = nil
    }

    func prepare(seed: [UInt8], birthday: BlockHeight, mode: WalletInitMode) throws {
        lock.lock()
        defer { lock.unlock() }
        try prepareLocked(seed: seed, birthday: birthday, mode: mode, preserving: nil)
    }

    /// Tears down and recreates the Rust wallet handle using the last prepared seed so
    /// a stalled or disconnected gRPC session actually reconnects on retry. The Nym tunnel
    /// stays: chat uses it too, and Rust replaces it when it turns out to be dead.
    func reconnectForRetry() throws {
        lock.lock()
        let seed = lastPreparedSeed
        let birthday = lastPreparedBirthday
        lock.unlock()
        guard let seed else { return }

        stopPolling()
        let prev = latestState
        updateState(SynchronizerState(
            syncStatus: .syncing(progress: 0.05),
            confirmedBalance: prev.confirmedBalance,
            latestBlockHeight: prev.latestBlockHeight,
            activeSyncMethod: prev.activeSyncMethod,
            fallbackReason: prev.fallbackReason,
            fallbackUserMessage: prev.fallbackUserMessage,
            lightwalletdConnected: false,
            lightStatusMessage: prev.lightStatusMessage,
            scannedHeight: prev.scannedHeight,
            omrOverflowHeight: prev.omrOverflowHeight,
            clueKeyStatus: prev.clueKeyStatus
        ))
        WalletNetworkWarmStart.startIfNeeded()

        lock.lock()
        defer { lock.unlock() }
        guard let currentSeed = lastPreparedSeed else { return }
        try prepareLocked(
            seed: currentSeed,
            birthday: birthday,
            mode: .existingWallet,
            preserving: prev
        )
    }

    private func prepareLocked(
        seed: [UInt8],
        birthday: BlockHeight,
        mode: WalletInitMode,
        preserving previous: SynchronizerState?
    ) throws {
        if mode == .newWallet || mode == .restoreWallet {
            _pinnedReceiveAddress = nil
            PinnedReceiveAddressStore.clear(defaults: pinDefaults)
        } else if _pinnedReceiveAddress == nil {
            _pinnedReceiveAddress = PinnedReceiveAddressStore.load(defaults: pinDefaults)
        }
        lastPreparedSeed = seed
        lastPreparedBirthday = birthday

        let (walletDbPath, cachePath) = try {
            WalletSyncPrivacy.purgeLegacyKey()
            let words = try Self.parseMnemonicWords(from: seed)
            let conn = try Self.resolveConnectionConfig()
            let paths = Self.prepareStoragePaths(mode: mode, releasing: &_handle)
            let config = DrkBootstrapConfig(
                network: DarkfiNetwork.activeLabel,
                mnemonic: words,
                walletDbPath: paths.walletDbPath,
                cachePath: paths.cachePath,
                walletPass: DrkWalletPassStore.forMnemonic(words: words),
                lightwalletServerUrl: conn.endpoint,
                birthdayHeight: Self.resolvedBirthdayHeight(birthday: birthday, mode: mode),
                lightwalletTlsPinSha256: conn.resolvedTlsPin.map { [UInt8]($0) },
                useTor: conn.torForWallet,
                torSocksPort: conn.socksPort,
                useNym: conn.nymForWallet,
                nymSocksPort: conn.nymSocksPort,
                darkfidRpcUrl: nil,
                unifomrV4Enabled: WalletSyncPrivacy.unifOmrV4Enabled
            )

            _handle = try Self.openHandleWithRecovery(
                config: config,
                walletDbPath: paths.walletDbPath,
                cachePath: paths.cachePath
            )
            if let root = NighthawkIdentityBridge.nhidRootFromWalletMnemonic(words) {
                let storage = ChatSecureStorage()
                storage.setNhidRoot(root)
                let epoch = storage.dmEpoch
                if let derived = NighthawkIdentityBridge.deriveNhIdentity(
                    nhidRoot: root,
                    personaIndex: 0,
                    dmEpoch: epoch
                ) {
                    storage.setNhidDisplay(derived.nhid)
                    storage.setDerivedDmKeypair(
                        publicKey: derived.dmPublicKeyB58,
                        secretKey: derived.dmSecretKeyB58
                    )
                }
                storage.setNhidWalletBacked(true)
            }
            return paths
        }()
        Self.protectWalletStorage(walletDbPath: walletDbPath, cachePath: cachePath)

        // Surface chain reorgs to SynchronizerState (and any UI observing the stream).
        let manager = WalletHandleManager.shared
        _handle?.setReorgCallback(callback: ReorgCallbackBridge { event in
            manager.mutateState { state in
                state.fallbackUserMessage = event.summaryMessage
                state.fallbackReason = "Reorg"
            }
        })

        if let prev = previous {
            updateState(SynchronizerState(
                syncStatus: .syncing(progress: 0.05),
                confirmedBalance: prev.confirmedBalance,
                latestBlockHeight: prev.latestBlockHeight,
                activeSyncMethod: prev.activeSyncMethod,
                fallbackReason: prev.fallbackReason,
                fallbackUserMessage: prev.fallbackUserMessage,
                lightwalletdConnected: false,
                lightStatusMessage: prev.lightStatusMessage,
                scannedHeight: prev.scannedHeight,
                omrOverflowHeight: prev.omrOverflowHeight,
                clueKeyStatus: prev.clueKeyStatus
            ))
        } else {
            updateState(SynchronizerState(
                syncStatus: .unprepared,
                confirmedBalance: 0,
                latestBlockHeight: 0
            ))
        }
    }

    private func zeroizeSeedLocked() {
        lastPreparedSeed?.withUnsafeMutableBytes { buf in
            buf.initializeMemory(as: UInt8.self, repeating: 0)
        }
        lastPreparedSeed = nil
        lastPreparedBirthday = 0
    }

    func wipe() {
        stopPolling()
        lock.lock()
        defer { lock.unlock() }
        SentTransactionTimes.reset()
        _handle = nil
        _pinnedReceiveAddress = nil
        PinnedReceiveAddressStore.clear(defaults: pinDefaults)
        zeroizeSeedLocked()
        updateState(.zero)
    }

    /// Drop the live handle and delete on-disk wallet + cache databases.
    /// Keeps Keychain seed / wallet_pass so the user can reopen and rescan.
    func nukeLocalDatabases() {
        stopPolling()
        lock.lock()
        defer { lock.unlock() }
        SentTransactionTimes.reset()
        _handle = nil
        _pinnedReceiveAddress = nil
        PinnedReceiveAddressStore.clear(defaults: pinDefaults)
        zeroizeSeedLocked()
        updateState(.zero)

        // swiftlint:disable:next force_unwrapping
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        Self.removeWalletDatabaseFiles(in: docs)
        let paths = [
            docs.appendingPathComponent("darkfi_cache").path,
            docs.appendingPathComponent("ios_wallet_address.txt").path
        ]
        for path in paths {
            try? FileManager.default.removeItem(atPath: path)
        }
    }
}

// MARK: - Sync Status & Bootstrap Helpers
extension WalletHandleManager {
    private struct ResolvedConnectionConfig {
        let endpoint: String
        let resolvedTlsPin: Data?
        let torForWallet: Bool
        let nymForWallet: Bool
        let socksPort: UInt16
        let nymSocksPort: UInt16
    }

    static func deriveSyncStatus(light: DrkLightSyncState, fallback: DarkfiSyncStatus) -> DarkfiSyncStatus {
        let tip = UInt32(truncatingIfNeeded: max(0, light.chainTip))
        let scanned = UInt32(truncatingIfNeeded: max(0, light.scannedHeight))
        let lowerStatus = light.status.lowercased()
        if light.protoVersionMismatch {
            return .error(light.statusMessage.isEmpty ? "Protocol version mismatch" : light.statusMessage)
        }
        switch lowerStatus {
        case "synced":
            return .upToDate
        case "syncing", "scanning", "connecting", "retrying":
            let progress: Float = (light.chainTip > 0 && scanned < tip)
                ? Float(scanned) / Float(max(tip, 1))
                : 0.05
            return .syncing(progress: progress)
        case "disconnected":
            return .unprepared
        case "stopped":
            return .stopped
        default:
            if lowerStatus.contains("error") || lowerStatus.contains("fail") {
                return .error(light.statusMessage.isEmpty ? light.status : light.statusMessage)
            }
            if light.chainTip > 0 && scanned < tip {
                return .syncing(progress: Float(scanned) / Float(max(tip, 1)))
            }
            if SynchronizerState.lightwalletdLive(light.status) {
                return .upToDate
            }
            return fallback == .upToDate ? .unprepared : fallback
        }
    }

    static func normalizeTokenId(_ tokenId: String?, tokenBalances: [DrkTokenBalance]) -> String? {
        guard let raw = tokenId?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if raw.caseInsensitiveCompare("DRK") == .orderedSame ||
            raw == "241vANigf1Cy3ytjM1KHXiVECxgxdK4yApddL8KcLssb" {
            return nil
        }
        if let label = tokenBalances.first(where: { $0.tokenId == raw })?.displayLabel?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           label.caseInsensitiveCompare("DRK") == .orderedSame {
            return nil
        }
        return raw
    }

    private func pollBackgroundSync() {
        guard let handle = handle else { return }
        let light = handle.lightSyncSnapshot()
        let prev = latestState
        let balance = (try? handle.confirmedBalanceAtomic()) ?? prev.confirmedBalance
        let tip = UInt32(truncatingIfNeeded: max(0, light.chainTip))
        let scanned = UInt32(truncatingIfNeeded: max(0, light.scannedHeight))
        let connected = SynchronizerState.lightwalletdLive(light.status)
        let syncStatus = Self.deriveSyncStatus(light: light, fallback: prev.syncStatus)
        let next = SynchronizerState(
            syncStatus: syncStatus,
            confirmedBalance: balance,
            latestBlockHeight: tip > 0 ? tip : prev.latestBlockHeight,
            activeSyncMethod: DarkfiSyncMethod(light.syncMethod),
            fallbackReason: String(describing: light.fallbackReason),
            fallbackUserMessage: light.fallbackUserMessage,
            lightwalletdConnected: connected,
            lightStatusMessage: light.statusMessage,
            scannedHeight: scanned,
            omrOverflowHeight: light.omrOverflowHeight,
            clueKeyStatus: DarkfiClueKeyStatus(light.clueKeyStatus)
        )
        guard next.confirmedBalance != prev.confirmedBalance
            || next.latestBlockHeight != prev.latestBlockHeight
            || next.scannedHeight != prev.scannedHeight
            || next.syncStatus != prev.syncStatus
            || next.lightwalletdConnected != prev.lightwalletdConnected
            || next.activeSyncMethod != prev.activeSyncMethod
            || next.lightStatusMessage != prev.lightStatusMessage
            || next.fallbackReason != prev.fallbackReason
            || next.fallbackUserMessage != prev.fallbackUserMessage
            || next.omrOverflowHeight != prev.omrOverflowHeight
            || next.clueKeyStatus != prev.clueKeyStatus else {
            return
        }
        updateState(next)
    }

    /// Greatest multiple of 1000 strictly below `tip`. `0` only when the tip is below 1,001.
    public static func checkpointBirthday(_ tip: BlockHeight) -> BlockHeight {
        if tip == 0 { return 0 }
        let behind = tip - 1
        return behind - (behind % 1_000)
    }

    /// Current lightwalletd chain tip, read before a new wallet exists.
    ///
    /// Same endpoint, TLS pin, and Nym/Tor/direct route as `prepare`, through
    /// blackhawk's `lightwalletChainTip`. Blocks until the route is up.
    public static func lightwalletChainTip() throws -> BlockHeight {
        WalletNetworkWarmStart.ensureNetworkStorageConfigured()
        TransportHooks.setDirectDisabled(UserPreferencesStorage.live.disableDirectConnection)
        let conn = try resolveConnectionConfig()
        let cachePath = walletStoragePaths().cachePath
        try? FileManager.default.createDirectory(atPath: cachePath, withIntermediateDirectories: true)
        // Module-qualified: unqualified, this resolves to this static method, not the FFI.
        return try DarkfiCore.lightwalletChainTip(
            lightwalletServerUrl: conn.endpoint,
            lightwalletTlsPinSha256: conn.resolvedTlsPin.map { [UInt8]($0) },
            useTor: conn.torForWallet,
            torSocksPort: conn.socksPort,
            useNym: conn.nymForWallet,
            nymSocksPort: conn.nymSocksPort,
            cachePath: cachePath
        )
    }

    private struct WalletStoragePaths {
        let docs: URL
        let walletDbPath: String
        let cachePath: String
    }

    private static func walletStoragePaths() -> WalletStoragePaths {
        // swiftlint:disable:next force_unwrapping
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let walletDbPath = docs.appendingPathComponent("darkfi_wallet.db").path
        let cachePath = docs.appendingPathComponent("darkfi_cache").path
        return WalletStoragePaths(docs: docs, walletDbPath: walletDbPath, cachePath: cachePath)
    }

    private static func prepareStoragePaths(
        mode: WalletInitMode,
        releasing handle: inout DarkfiWalletHandle?
    ) -> (walletDbPath: String, cachePath: String) {
        let paths = walletStoragePaths()
        let docs = paths.docs
        let walletDbPath = paths.walletDbPath
        let cachePath = paths.cachePath

        // Release any open sled/sqlite handles before wiping or reopening.
        handle = nil

        switch mode {
        case .newWallet, .restoreWallet:
            removeWalletDatabaseFiles(in: docs)
            removeWalletCache(at: cachePath)
        case .existingWallet:
            break
        }
        try? FileManager.default.createDirectory(atPath: cachePath, withIntermediateDirectories: true)
        protectWalletStorage(walletDbPath: walletDbPath, cachePath: cachePath)
        return (walletDbPath, cachePath)
    }

    /// Clears wallet cache state but keeps `arti/`. The new-wallet chain tip
    /// call may already have Tor running with its state in that directory.
    private static func removeWalletCache(at cachePath: String) {
        let fileManager = FileManager.default
        let cacheURL = URL(fileURLWithPath: cachePath, isDirectory: true)
        guard let entries = try? fileManager.contentsOfDirectory(at: cacheURL, includingPropertiesForKeys: nil) else {
            try? fileManager.removeItem(at: cacheURL)
            return
        }
        for entry in entries where entry.lastPathComponent != "arti" {
            try? fileManager.removeItem(at: entry)
        }
    }

    private static func removeWalletDatabaseFiles(in docs: URL) {
        let fileManager = FileManager.default
        let directPaths = [
            "darkfi_wallet.db",
            "darkfi_wallet.db-wal",
            "darkfi_wallet.db-shm",
            "darkfi_wallet.db-journal"
        ]
        for name in directPaths {
            try? fileManager.removeItem(at: docs.appendingPathComponent(name))
        }
        if let entries = try? fileManager.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil) {
            for entry in entries where entry.lastPathComponent.hasPrefix("darkfi_wallet.db.quarantine-") {
                try? fileManager.removeItem(at: entry)
            }
        }
    }

    private static func protectWalletStorage(walletDbPath: String, cachePath: String) {
        excludeAndProtect(URL(fileURLWithPath: cachePath, isDirectory: true))
        for suffix in ["", "-wal", "-shm", "-journal"] {
            excludeAndProtect(URL(fileURLWithPath: walletDbPath + suffix))
        }
    }

    private static func excludeAndProtect(_ url: URL) {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path) else { return }
        var mutable = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? mutable.setResourceValues(values)
        try? fileManager.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
    }

    private static func parseMnemonicWords(from seed: [UInt8]) throws -> [String] {
        let mnemonicString = String(data: Data(seed), encoding: .utf8) ?? ""
        let words = mnemonicString
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ")
            .map(String.init)
        guard !words.isEmpty else {
            throw DarkfiWalletNativeError.InvalidBootstrapConfig(
                message: "Empty mnemonic phrase — cannot initialize wallet"
            )
        }
        return words
    }

    private static func resolveConnectionConfig() throws -> ResolvedConnectionConfig {
        let storedEndpoint = UserPreferencesStorage.live.customLightwalletdServer
        var endpoint = (storedEndpoint?.isEmpty == false ? storedEndpoint : nil)
            ?? WalletHandleManager.defaultDarkfidEndpoint
        endpoint = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)

        if !endpoint.contains("://") {
            let lowerPort = endpoint.split(separator: ":").last
            endpoint = lowerPort == "443" ? "https://\(endpoint)" : "tcp://\(endpoint)"
        }

        // Fail-closed TLS pin verification before opening any remote HTTPS/TLS endpoint.
        let resolvedTlsPin = LightwalletTlsPin.activePinsOrNil()
        if LightwalletTlsPin.requiresPin(forEndpoint: endpoint) && resolvedTlsPin == nil {
            throw DarkfiWalletNativeError.InvalidBootstrapConfig(
                message: "TLS pin (LIGHTWALLET_TLS_PIN_SHA256) is required for remote HTTPS lightwalletd endpoints."
            )
        }

        let walletNetwork = SessionPrivacyOverride.resolved(
            stored: UserPreferencesStorage.live.walletPrivacyNetwork
        )
        let torForWallet = walletNetwork == .tor
        let nymForWallet = walletNetwork == .nym
        let socksHost = TorDarkfidEndpoint.torSocksHost(
            stored: UserPreferencesStorage.live.torSocksHost,
            usesBuiltInTor: UserPreferencesStorage.live.useEmbeddedTor
        )
        let socksPort = UInt16(UserPreferencesStorage.live.torSocksPort ?? "9050")
            ?? TorDarkfidEndpoint.defaultSocksPort
        let nymSocksPort = NighthawkSetting.PrivacyNetwork.nymSocksPort

        endpoint = TorDarkfidEndpoint.toConnectUrl(
            endpoint: endpoint,
            torEnabled: walletNetwork != .direct,
            socksHost: nymForWallet ? TorDarkfidEndpoint.defaultSocksHost : socksHost,
            socksPort: nymForWallet ? nymSocksPort : socksPort
        )
        return ResolvedConnectionConfig(
            endpoint: endpoint,
            resolvedTlsPin: resolvedTlsPin,
            torForWallet: torForWallet,
            nymForWallet: nymForWallet,
            socksPort: socksPort,
            nymSocksPort: nymSocksPort
        )
    }

    static func resolvedBirthdayHeight(birthday: BlockHeight, mode: WalletInitMode) -> Int64 {
        switch mode {
        case .newWallet:
            // Checkpoint birthday stored at create.
            return Int64(birthday)
        case .restoreWallet, .existingWallet:
            // 0 means an unknown birthday: scan from the start. The core reads a plain 0 as a wallet
            // made just now, and would skip the whole chain when no block was scanned yet.
            return birthday == 0 ? -1 : Int64(birthday)
        }
    }

    private static func openHandleWithRecovery(
        config: DrkBootstrapConfig,
        walletDbPath: String,
        cachePath: String
    ) throws -> DarkfiWalletHandle {
        do {
            return try DarkfiWalletHandle(config: config)
        } catch let error as DarkfiWalletNativeError {
            guard case .NativeDrkUnavailable(let message) = error else {
                throw error
            }
            switch WalletDbRecovery.step(forNativeDrkMessage: message) {
            case .rethrow:
                throw error
            case .clearCacheOnly:
                WalletDbRecovery.replaceCacheDirectory(at: cachePath)
                return try DarkfiWalletHandle(config: config)
            case .quarantineWalletAndClearCache:
                try WalletDbRecovery.quarantineWalletDatabase(at: walletDbPath)
                WalletDbRecovery.replaceCacheDirectory(at: cachePath)
                return try DarkfiWalletHandle(config: config)
            }
        }
    }
}

// MARK: - Sync method mapping (shared Rust model → app model)
extension DarkfiSyncMethod {
    init(_ core: SyncMethod) {
        switch core {
        case .unifOmr: self = .unifOmr
        case .trialDecrypt: self = .trialDecrypt
        case .unknown: self = .unknown
        }
    }
}

/// Bridges UniFFI `ReorgEventCallback` into the synchronizer state stream.
private final class ReorgCallbackBridge: ReorgEventCallback, @unchecked Sendable {
    private let handler: @Sendable (ReorgEvent) -> Void

    init(handler: @escaping @Sendable (ReorgEvent) -> Void) {
        self.handler = handler
    }

    func onReorg(event: ReorgEvent) {
        handler(event)
    }
}
