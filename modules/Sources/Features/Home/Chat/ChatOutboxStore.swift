import Foundation
import Models

/// Outgoing chat sends (AES-GCM encrypted at rest): messages typed offline, flushed when
/// DarkIRC reports connected, and DMs to Nighthawk contacts kept until the contact
/// acknowledges them (`delivery == "awaiting_ack"`).
public actor ChatOutboxStore {
    public static let shared = ChatOutboxStore()

    public struct Record: Codable, Equatable, Sendable {
        public var id: String
        public var channel: String
        public var text: String
        /// queued | sending | awaiting_ack | failed | evicted
        public var delivery: String
        /// blackhawk delivery id, set once sent to a contact that acknowledges.
        public var deliveryId: String?
        /// Resends so far.
        public var attempts: Int?
        /// Earliest time for the next resend.
        public var nextAttemptAt: Date?

        public init(
            id: String,
            channel: String,
            text: String,
            delivery: String,
            deliveryId: String? = nil,
            attempts: Int? = nil,
            nextAttemptAt: Date? = nil
        ) {
            self.id = id
            self.channel = channel
            self.text = text
            self.delivery = delivery
            self.deliveryId = deliveryId
            self.attempts = attempts
            self.nextAttemptAt = nextAttemptAt
        }
    }

    private let encryptedFileURL: URL
    private let loadOutcome: @Sendable (URL) -> ChatEncryptedFileStore.LoadOutcome
    static let maxRecords = 200
    private static let maxAcknowledgedIds = 2_000

    private var records: [Record] = []
    /// Never-sent messages dropped over the cap, kept until the chat shows them as failed.
    private var evicted: [Record] = []
    /// Delivery ids acknowledged in this actor session, preventing a fast-ACK race from requeuing.
    private var acknowledgedDeliveryIds: Set<String> = []
    private var acknowledgedOrder: [String] = []
    private var loaded = false

    public init(fileURL: URL? = nil) {
        self.encryptedFileURL = Self.resolveFileURL(fileURL)
        self.loadOutcome = ChatEncryptedFileStore.loadOutcome
    }

    init(
        fileURL: URL,
        loadOutcome: @escaping @Sendable (URL) -> ChatEncryptedFileStore.LoadOutcome
    ) {
        self.encryptedFileURL = fileURL
        self.loadOutcome = loadOutcome
    }

    private static func resolveFileURL(_ fileURL: URL?) -> URL {
        if let fileURL {
            return fileURL
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        var dir = base.appendingPathComponent("nighthawk-chat", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
        return dir.appendingPathComponent("chat_outbox_v1.enc")
    }

    @discardableResult
    public func enqueue(id: String? = nil, channel: String, text: String) -> String {
        ensureLoaded()
        let recordId = id ?? "queued-\(UUID().uuidString)"
        if !records.contains(where: { $0.id == recordId }) {
            records.append(Record(id: recordId, channel: channel, text: text, delivery: "queued"))
        }
        evictToCap()
        persist()
        return recordId
    }

    public func loadAll() -> [Record] {
        ensureLoaded()
        return records
    }

    public func updateDelivery(id: String, delivery: String) {
        ensureLoaded()
        guard let idx = records.firstIndex(where: { $0.id == id }) else { return }
        records[idx].delivery = delivery
        persist()
    }

    /// Whether `deliveryId` was already acknowledged in this actor or persisted in `ChatDeliveryStore`.
    public func isDeliveryAcknowledged(_ deliveryId: String) -> Bool {
        guard !deliveryId.isEmpty else { return false }
        return acknowledgedDeliveryIds.contains(deliveryId) || ChatDeliveryStore.isDelivered(deliveryId)
    }

    /// Atomically transitions a queued record to `"sending"`, returning false if already claimed or sent.
    public func claimForSend(id: String) -> Bool {
        ensureLoaded()
        guard let idx = records.firstIndex(where: { $0.id == id }),
              records[idx].delivery == "queued",
              records[idx].deliveryId?.isEmpty ?? true else {
            return false
        }
        records[idx].delivery = "sending"
        persist()
        return true
    }

    /// Atomically claims a due `awaiting_ack` record for resend, dropping it if already acknowledged.
    public func claimForResend(id: String, now: Date) -> Record? {
        ensureLoaded()
        guard let idx = records.firstIndex(where: { $0.id == id }),
              records[idx].delivery != "failed",
              records[idx].delivery != "sending",
              let deliveryId = records[idx].deliveryId else {
            return nil
        }
        if isDeliveryAcknowledged(deliveryId) {
            records.remove(at: idx)
            persist()
            return nil
        }
        guard (records[idx].nextAttemptAt ?? .distantPast) <= now else { return nil }
        records[idx].delivery = "sending"
        persist()
        return records[idx]
    }

    /// Keep a sent DM until the contact acknowledges `deliveryId`.
    /// Skips inserting if `deliveryId` was already acknowledged (fast-ACK race).
    public func trackAwaitingAck(id: String, channel: String, text: String, deliveryId: String, nextAttemptAt: Date) {
        ensureLoaded()
        if isDeliveryAcknowledged(deliveryId) {
            let before = records.count
            records.removeAll { $0.id == id || $0.deliveryId == deliveryId }
            if records.count != before {
                persist()
            }
            return
        }
        records.removeAll { $0.id == id }
        records.append(
            Record(
                id: id,
                channel: channel,
                text: text,
                delivery: "awaiting_ack",
                deliveryId: deliveryId,
                attempts: 0,
                nextAttemptAt: nextAttemptAt
            )
        )
        evictToCap()
        persist()
    }

    public func update(id: String, _ transform: @Sendable (inout Record) -> Void) {
        ensureLoaded()
        guard let idx = records.firstIndex(where: { $0.id == id }) else { return }
        transform(&records[idx])
        persist()
    }

    /// Drop the message the contact acknowledged.
    public func removeByDeliveryId(_ deliveryId: String) {
        ensureLoaded()
        recordAcknowledged(deliveryId)
        let before = records.count
        records.removeAll { $0.deliveryId == deliveryId }
        if records.count != before {
            persist()
        }
    }

    public func remove(id: String) {
        ensureLoaded()
        records.removeAll { $0.id == id }
        evicted.removeAll { $0.id == id }
        persist()
    }

    /// Drop what still waits for a contact that was removed. It must not go to whoever is saved
    /// next under that name.
    public func removeAll(channel: String) {
        ensureLoaded()
        let isSame: (Record) -> Bool = { $0.channel.caseInsensitiveCompare(channel) == .orderedSame }
        records.removeAll(where: isSame)
        evicted.removeAll(where: isSame)
        persist()
    }

    public func clearAll() {
        records = []
        evicted = []
        acknowledgedDeliveryIds = []
        acknowledgedOrder = []
        loaded = true
        ChatEncryptedFileStore.remove(encryptedURL: encryptedFileURL)
        ChatEncryptedFileStore.removeQuarantined(for: encryptedFileURL)
    }

    /// Never-sent messages dropped over the cap. The caller shows each one as failed,
    /// then removes it.
    public func loadEvicted() -> [Record] {
        ensureLoaded()
        return evicted
    }

    /// Over the cap, drop the oldest failed record, which the chat already shows as failed.
    /// Next goes the oldest sent one: it is only resent no more, and still shows as relayed.
    /// A message that was never sent goes last.
    private func evictToCap() {
        while records.count > Self.maxRecords {
            if let index = records.firstIndex(where: { $0.delivery == "failed" })
                ?? records.firstIndex(where: { $0.deliveryId != nil }) {
                records.remove(at: index)
            } else {
                var dropped = records.removeFirst()
                dropped.delivery = "evicted"
                dropped.text = "" // The chat history has it, so only a small stub stays here.
                evicted.append(dropped)
            }
        }
        // Stubs wait for a chat to report them. With no chat open they must not pile up.
        if evicted.count > Self.maxRecords {
            evicted.removeFirst(evicted.count - Self.maxRecords)
        }
    }

    private func recordAcknowledged(_ deliveryId: String) {
        guard !deliveryId.isEmpty, acknowledgedDeliveryIds.insert(deliveryId).inserted else { return }
        acknowledgedOrder.append(deliveryId)
        if acknowledgedOrder.count > Self.maxAcknowledgedIds {
            let dropCount = acknowledgedOrder.count - Self.maxAcknowledgedIds
            for old in acknowledgedOrder.prefix(dropCount) {
                acknowledgedDeliveryIds.remove(old)
            }
            acknowledgedOrder.removeFirst(dropCount)
        }
    }
}

// MARK: - Encrypted file

extension ChatOutboxStore {
    private func ensureLoaded() {
        guard !loaded else { return }
        switch loadOutcome(encryptedFileURL) {
        case .missing:
            loaded = true
            if !records.isEmpty || !evicted.isEmpty {
                persist()
            }
        case .unavailable:
            return
        case .corrupt:
            recoverFromCorruptDiskFile()
        case let .loaded(data):
            guard let decoded = try? JSONDecoder().decode([Record].self, from: data) else {
                recoverFromCorruptDiskFile()
                return
            }
            mergeDecodedRecords(decoded)
        }
    }

    private func mergeDecodedRecords(_ decoded: [Record]) {
        var needsPersist = !records.isEmpty || !evicted.isEmpty
        let diskEvicted = decoded.filter { $0.delivery == "evicted" }
        var diskRecords: [Record] = []
        for raw in decoded where raw.delivery != "evicted" {
            if let deliveryId = raw.deliveryId, isDeliveryAcknowledged(deliveryId) {
                needsPersist = true
                continue
            }
            var record = raw
            if record.delivery == "sending" {
                // A send claim cannot outlive its process; recover so the next flush transmits it.
                if let deliveryId = record.deliveryId, !deliveryId.isEmpty {
                    record.delivery = "awaiting_ack"
                } else {
                    record.deliveryId = nil
                    record.delivery = "queued"
                }
                needsPersist = true
            }
            diskRecords.append(record)
        }
        let diskEvictedIds = Set(diskEvicted.map(\.id))
        let diskRecordIds = Set(diskRecords.map(\.id))
        evicted = diskEvicted + evicted.filter { !diskEvictedIds.contains($0.id) }
        records = diskRecords + records.filter { !diskRecordIds.contains($0.id) }
        let mergedCount = records.count + evicted.count
        evictToCap()
        if records.count + evicted.count != mergedCount {
            needsPersist = true
        }
        loaded = true
        if needsPersist {
            persist()
        }
    }

    private func recoverFromCorruptDiskFile() {
        guard ChatEncryptedFileStore.quarantine(encryptedURL: encryptedFileURL) != nil else {
            return
        }
        loaded = true
        if !records.isEmpty || !evicted.isEmpty {
            persist()
        }
    }

    private func persist() {
        guard loaded else { return }
        guard let data = try? JSONEncoder().encode(evicted + records) else { return }
        ChatEncryptedFileStore.saveAsync(data, encryptedURL: encryptedFileURL)
    }
}
