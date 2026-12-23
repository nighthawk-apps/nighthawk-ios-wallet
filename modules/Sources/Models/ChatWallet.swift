import CryptoKit
import DarkfiCore
import Foundation
import Generated

/// Delivery of an outgoing chat line.
public enum ChatDeliveryState: String, Equatable {
    case queued
    case sending
    case relayed
    /// The contact acknowledged it (Nighthawk contacts only).
    case delivered
    case failed
}

/// On-chain receipt posted into a chat thread.
public enum ChatReceiptPhase: String, Equatable, Codable {
    case pending
    case broadcasted
    case confirmed
    case failed
}

public struct NighthawkContact: Equatable, Identifiable {
    public var id: String
    public var nickname: String
    public var dmPublicKey: String
    public var walletAddress: String?
    public var ratchetCapable: Bool
    public var nhId: String?
    public var dmEpoch: UInt64?
    public var capabilities: [String]

    public init(
        id: String,
        nickname: String,
        dmPublicKey: String,
        walletAddress: String? = nil,
        ratchetCapable: Bool = false,
        nhId: String? = nil,
        dmEpoch: UInt64? = nil,
        capabilities: [String] = []
    ) {
        self.id = id
        self.nickname = nickname
        self.dmPublicKey = dmPublicKey
        self.walletAddress = walletAddress
        self.ratchetCapable = ratchetCapable
        self.nhId = nhId
        self.dmEpoch = dmEpoch
        self.capabilities = capabilities
    }
}

public enum NighthawkContacts {
    public static func safetyNumber(localNhid: String, peerNhid: String) -> String {
        NighthawkIdentityBridge.safetyNumberForNhids(localNhid: localNhid, peerNhid: peerNhid)
    }

    public static func safetyNumber(dmPublicKey: String, walletAddress: String?) -> String {
        let trimmedKey = dmPublicKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAddr = walletAddress?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let material = "\(trimmedKey)|\(trimmedAddr)"
        let digest = Array(SHA256.hash(data: Data(material.utf8)))
        let groups = (0..<10).map { idx in
            let offset = idx * 3
            let chunk =
                (Int(digest[offset]) << 16)
                    | (Int(digest[offset + 1]) << 8)
                    | Int(digest[offset + 2])
            return String(format: "%05d", chunk % 100_000)
        }
        return groups.joined(separator: " ")
    }

    /// Wallet receive identity is a DarkFi address in a `drk:` invoice.
    /// Returns nil when the contact has no DarkFi address. DAO ids are DarkFi bullas, not this URI.
    public static func inviteUri(_ contact: NighthawkContact) -> String? {
        let addr = contact.walletAddress?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !addr.isEmpty else { return nil }
        return "drk:\(addr)"
    }

    /// Share string for a DM key without an NHID root: the bare Base58 key (nothing to sign).
    public static func contactCardUri(
        nhId: String? = nil,
        dmPublicKey: String,
        dmEpoch: UInt64 = 0,
        nickname: String? = nil,
        capabilities: [String] = NighthawkIdentityBridge.defaultCapabilities
    ) -> String? {
        let uri = NighthawkIdentityBridge.formatContactCard(
            nhidRoot: nil,
            nhid: nhId,
            dmPublicKeyB58: dmPublicKey,
            dmEpoch: dmEpoch,
            nickname: nickname,
            capabilities: capabilities
        )
        return uri.isEmpty ? nil : uri
    }

    /// Contact from a scanned or pasted invite. Only a signed card blackhawk verified brings an
    /// NHID, DM epoch, capabilities, or the post-quantum key. An unsigned `nighthawk://contact?`
    /// link and a raw 32-byte DarkFi/DarkIRC base58 key import that DM key and nothing else.
    public static func parseInvite(_ raw: String) -> NighthawkContact? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let card = dmIdentityCard(trimmed) {
            return contact(from: card)
        }

        let lower = trimmed.lowercased()
        guard let parsed = PaymentRequestUri.parse(trimmed),
              lower.hasPrefix("drk:") || lower.hasPrefix("darkfi:")
        else { return nil }
        guard !parsed.address.isEmpty else { return nil }
        return NighthawkContact(
            id: parsed.address,
            nickname: "",
            dmPublicKey: "",
            walletAddress: parsed.address
        )
    }

    /// Maps a parsed card to a contact, dropping every identity field an unverified card claims.
    public static func contact(from card: NhidParsedCard) -> NighthawkContact {
        let verified = card.signatureVerified
        let nick = verified ? (card.nickname ?? "") : ""
        let dmKey = card.dmPublicKeyB58
        let nhId = verified ? card.nhid : nil
        let id = !nick.isEmpty ? nick.lowercased() : (nhId ?? dmKey)
        return NighthawkContact(
            id: id,
            nickname: nick,
            dmPublicKey: dmKey,
            walletAddress: verified ? card.walletAddress : nil,
            ratchetCapable: verified && card.ratchetCapable,
            nhId: nhId,
            dmEpoch: verified ? card.dmEpoch : nil,
            capabilities: verified ? card.capabilities : ["dm"]
        )
    }

    /// Signed card, unsigned contact link, JSON card, or a whole-input 32-byte DM key.
    private static func dmIdentityCard(_ trimmed: String) -> NhidParsedCard? {
        let lower = trimmed.lowercased()
        let shaped = lower.hasPrefix("nighthawk://card")
            || lower.hasPrefix("nighthawk://contact")
            || (trimmed.hasPrefix("{") && trimmed.hasSuffix("}"))
            || NighthawkIdentityBridge.isDmPublicKey(trimmed)
        guard shaped,
              let card = NighthawkIdentityBridge.parseContactCard(trimmed),
              !card.dmPublicKeyB58.isEmpty else { return nil }
        return card
    }
}

public enum ChatLinkGuard {
    public static func isClearnetHttp(_ url: String) -> Bool {
        let lower = url.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower.hasPrefix("http://") || lower.hasPrefix("https://")
    }

    /// First http(s) token in a chat line, without trailing punctuation.
    public static func firstClearnet(in text: String) -> String? {
        for token in text.split(whereSeparator: { $0.isWhitespace || $0 == "\n" }) {
            let raw = String(token).trimmingCharacters(in: CharacterSet(charactersIn: ".,;)]}>\"'"))
            if isClearnetHttp(raw) { return raw }
        }
        return nil
    }
}

public struct ChatReceipt: Equatable, Codable {
    public var id: String
    public var phase: ChatReceiptPhase
    public var amount: String
    public var address: String
    public var memo: String?
    public var txId: String?

    public init(
        id: String,
        phase: ChatReceiptPhase,
        amount: String,
        address: String,
        memo: String? = nil,
        txId: String? = nil
    ) {
        self.id = id
        self.phase = phase
        self.amount = amount
        self.address = address
        self.memo = memo
        self.txId = txId
    }
}

public enum ChatPaymentText {
    /// True when a payment card says all of `text`, so the raw link or receipt line need not be shown.
    public static func isOnlyPayment(_ text: String) -> Bool {
        if ChatReceiptCodec.parse(text) != nil { return true }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.contains(where: \.isWhitespace) && PaymentRequestUri.find(in: trimmed) != nil
    }
}

/// Wire form: `nh-receipt:v1|phase|id|amount|address|memoB64|-|txid|-`
public enum ChatReceiptCodec {
    public static let prefix = "nh-receipt:v1"

    public static func encode(_ receipt: ChatReceipt) -> String {
        let memo: String
        if let text = receipt.memo?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            memo = Data(text.utf8).base64EncodedString()
        } else {
            memo = "-"
        }
        let tx = receipt.txId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
            ? sanitize(receipt.txId ?? "")
            : "-"
        return [
            prefix,
            receipt.phase.rawValue,
            sanitize(receipt.id),
            sanitize(receipt.amount),
            sanitize(receipt.address),
            memo,
            tx
        ].joined(separator: "|")
    }

    public static func parse(_ text: String) -> ChatReceipt? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("\(prefix)|") else { return nil }
        let parts = trimmed.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 7, let phase = ChatReceiptPhase(rawValue: parts[1].lowercased()) else {
            return nil
        }
        let memo: String?
        if parts[5] == "-" {
            memo = nil
        } else if let data = Data(base64Encoded: parts[5]), let text = String(data: data, encoding: .utf8), !text.isEmpty {
            memo = text
        } else {
            memo = nil
        }
        let tx = parts[6].isEmpty || parts[6] == "-" ? nil : parts[6]
        return ChatReceipt(
            id: parts[2],
            phase: phase,
            amount: parts[3],
            address: parts[4],
            memo: memo,
            txId: tx
        )
    }

    private static func sanitize(_ value: String) -> String {
        value.replacingOccurrences(of: "|", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Live receipt phases. Broadcast is not confirmation.
public enum ChatReceiptBook {
    private static let pendingKey = "nighthawk.pendingChatReceipt"
    private static let pendingTargetKey = "nighthawk.pendingChatReceiptTarget"
    private static let readyKey = "nighthawk.readyChatReceiptId"
    private static let readyTargetKey = "nighthawk.readyChatReceiptTarget"
    private static let mapKey = "nighthawk.chatReceipts.v1"

    public static func stage(_ receipt: ChatReceipt, targetChannel: String? = nil) {
        var all = loadMap()
        all[receipt.id] = receipt
        saveMap(all)
        UserDefaults.standard.set(receipt.id, forKey: pendingKey)
        if let targetChannel = targetChannel?.trimmingCharacters(in: .whitespacesAndNewlines),
           !targetChannel.isEmpty {
            UserDefaults.standard.set(targetChannel, forKey: pendingTargetKey)
        } else {
            UserDefaults.standard.removeObject(forKey: pendingTargetKey)
        }
    }

    public static func lookup(id: String) -> ChatReceipt? {
        loadMap()[id]
    }

    @discardableResult
    public static func markBroadcasted(txId: String) -> (receipt: ChatReceipt, targetChannel: String?)? {
        guard let id = UserDefaults.standard.string(forKey: pendingKey), var receipt = lookup(id: id) else {
            return nil
        }
        receipt.phase = .broadcasted
        receipt.txId = txId
        var all = loadMap()
        all[id] = receipt
        saveMap(all)
        let targetChannel = UserDefaults.standard.string(forKey: pendingTargetKey)
        UserDefaults.standard.removeObject(forKey: pendingKey)
        UserDefaults.standard.removeObject(forKey: pendingTargetKey)
        UserDefaults.standard.set(id, forKey: readyKey)
        if let targetChannel, !targetChannel.isEmpty {
            UserDefaults.standard.set(targetChannel, forKey: readyTargetKey)
        } else {
            UserDefaults.standard.removeObject(forKey: readyTargetKey)
        }
        return (receipt, targetChannel)
    }

    public static func consumeReadyToPost() -> (receipt: ChatReceipt, targetChannel: String?)? {
        guard let id = UserDefaults.standard.string(forKey: readyKey),
              let receipt = lookup(id: id) else {
            return nil
        }
        let targetChannel = UserDefaults.standard.string(forKey: readyTargetKey)
        UserDefaults.standard.removeObject(forKey: readyKey)
        UserDefaults.standard.removeObject(forKey: readyTargetKey)
        return (receipt, targetChannel)
    }

    public static func clearPending() {
        if let id = UserDefaults.standard.string(forKey: pendingKey) {
            var all = loadMap()
            all.removeValue(forKey: id)
            saveMap(all)
        }
        UserDefaults.standard.removeObject(forKey: pendingKey)
        UserDefaults.standard.removeObject(forKey: pendingTargetKey)
    }

    public static func clearAll() {
        UserDefaults.standard.removeObject(forKey: pendingKey)
        UserDefaults.standard.removeObject(forKey: pendingTargetKey)
        UserDefaults.standard.removeObject(forKey: readyKey)
        UserDefaults.standard.removeObject(forKey: readyTargetKey)
        UserDefaults.standard.removeObject(forKey: mapKey)
    }

    private static func loadMap() -> [String: ChatReceipt] {
        guard let data = UserDefaults.standard.data(forKey: mapKey),
              let decoded = try? JSONDecoder().decode([String: ChatReceipt].self, from: data) else {
            return [:]
        }
        return decoded
    }

    private static func saveMap(_ map: [String: ChatReceipt]) {
        if let data = try? JSONEncoder().encode(map) {
            UserDefaults.standard.set(data, forKey: mapKey)
        }
    }
}

public enum ChatNotificationPolicy {
    public static let lockscreenText = L10n.Nighthawk.Notifications.newPrivateMessage
    public static let freshSeconds: TimeInterval = 90

    /// Installed by the app. Fails closed: locked until installed, and locked if the check throws.
    /// True while a wallet PIN or biometric lock is on and has not been passed this session.
    public static var isAppLocked: () throws -> Bool = { true }

    /// No lock, or the lock has been passed. A throwing check counts as locked.
    public static func appLocked() -> Bool {
        (try? isAppLocked()) ?? true
    }

    /// Wires the lock check to the PIN store, the biometric setting, and the session flag.
    /// Call once at launch. `biometricsEnabled` comes from the caller because Models cannot
    /// depend on the preferences store; a biometrics-only wallet is still a locked wallet.
    public static func installSessionLock(biometricsEnabled: @escaping () -> Bool) {
        isAppLocked = {
            sessionLocked(
                pinSet: SecurityPinStore.isPinSet(),
                biometricsEnabled: biometricsEnabled(),
                authenticated: WalletSessionAuth.isAuthenticated
            )
        }
    }

    /// Either lock (PIN or biometrics) blocks until the session has been authenticated.
    public static func sessionLocked(pinSet: Bool, biometricsEnabled: Bool, authenticated: Bool) -> Bool {
        (pinSet || biometricsEnabled) && !authenticated
    }

    public static func shouldAlert(
        isOutgoing: Bool,
        ownNick: String,
        nick: String,
        timestamp: Date,
        now: Date = Date()
    ) -> Bool {
        if isOutgoing { return false }
        let own = ownNick.trimmingCharacters(in: .whitespacesAndNewlines)
        if !own.isEmpty && nick.compare(own, options: .caseInsensitive) == .orderedSame { return false }
        if nick.compare("System", options: .caseInsensitive) == .orderedSame { return false }
        let age = now.timeIntervalSince(timestamp)
        if age > freshSeconds { return false }
        if timestamp.timeIntervalSince(now) > 5 { return false }
        return true
    }
}

/// True after the wallet PIN is entered this session, or when the wallet launched with no PIN.
/// Cleared when the wallet locks. Call answer and foreground call alerts read this.
///
/// The app marks when it went to the background. Once that is `awayLockSeconds` old the
/// session reads as unauthenticated, even before the scene turns `.active` again: a
/// notification Answer can be delivered before the reducer applies the away lock.
public enum WalletSessionAuth {
    /// Matches the splash away timer in `shouldResetToSplash`.
    public static let awayLockSeconds: TimeInterval = 10 * 60

    private static let gate = NSLock()
    private static var authenticated = false
    private static var awaySince: Date?

    public static var isAuthenticated: Bool {
        isAuthenticated(now: Date())
    }

    public static func isAuthenticated(now: Date) -> Bool {
        gate.lock()
        defer { gate.unlock() }
        return authenticated && !awayExpired(now: now)
    }

    public static func setAuthenticated(_ value: Bool) {
        gate.lock()
        authenticated = value
        gate.unlock()
    }

    /// Keeps the earliest away time, so a call taken in the background cannot restart it.
    public static func markBackgrounded(at date: Date) {
        gate.lock()
        if awaySince == nil { awaySince = date }
        gate.unlock()
    }

    /// Back in the foreground: an expired away time drops the session for good.
    public static func markForegrounded(now: Date) {
        gate.lock()
        if awayExpired(now: now) { authenticated = false }
        awaySince = nil
        gate.unlock()
    }

    private static func awayExpired(now: Date) -> Bool {
        guard let awaySince else { return false }
        return now.timeIntervalSince(awaySince) >= awayLockSeconds
    }
}

public enum ChatDeliveryLabel {
    /// Event-id prefix blackhawk gives every copy of an acknowledged DM.
    public static let ackedPrefix = "nhmsg:"

    /// The id the outbox stores when an online send fails, matching the bubble id
    /// `markOutgoingFailed` writes (`failed-` + the optimistic `local-…` id).
    public static func failedOutboxId(_ optimisticId: String) -> String {
        optimisticId.hasPrefix("failed-") ? optimisticId : "failed-\(optimisticId)"
    }

    public static func from(
        eventId: String,
        isOutgoing: Bool,
        deliveredIds: Set<String> = []
    ) -> ChatDeliveryState? {
        if eventId.hasPrefix("failed-") { return .failed }
        if eventId.hasPrefix("queued-") { return .queued }
        if eventId.hasPrefix("local-") { return .sending }
        if isOutgoing, eventId.hasPrefix(ackedPrefix),
           deliveredIds.contains(String(eventId.dropFirst(ackedPrefix.count))) {
            return .delivered
        }
        if isOutgoing { return .relayed }
        return nil
    }
}

/// Delivery ids the contact acknowledged, so "delivered" survives a restart.
/// Ids are random and say nothing about content; the newest 2,000 are kept.
public enum ChatDeliveryStore {
    private static let key = "nighthawk.chat.deliveredIds"
    private static let maxIds = 2_000
    private static let lock = NSLock()

    public static func load() -> Set<String> {
        lock.lock()
        defer { lock.unlock() }
        return Set(UserDefaults.standard.stringArray(forKey: key) ?? [])
    }

    public static func isDelivered(_ deliveryId: String) -> Bool {
        guard !deliveryId.isEmpty else { return false }
        return load().contains(deliveryId)
    }

    public static func clearAll() {
        lock.lock()
        defer { lock.unlock() }
        UserDefaults.standard.removeObject(forKey: key)
    }

    public static func markDelivered(_ deliveryId: String) {
        guard !deliveryId.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        var ids = UserDefaults.standard.stringArray(forKey: key) ?? []
        guard !ids.contains(deliveryId) else { return }
        ids.append(deliveryId)
        if ids.count > maxIds { ids.removeFirst(ids.count - maxIds) }
        UserDefaults.standard.set(ids, forKey: key)
    }
}
