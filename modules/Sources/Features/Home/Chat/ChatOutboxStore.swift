import Foundation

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
    static let maxRecords = 200

    private var records: [Record] = []
    /// Never-sent messages dropped over the cap, kept until the chat shows them as failed.
    private var evicted: [Record] = []
    private var loaded = false

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.encryptedFileURL = fileURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            var dir = base.appendingPathComponent("nighthawk-chat", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? dir.setResourceValues(values)
            self.encryptedFileURL = dir.appendingPathComponent("chat_outbox_v1.enc")
        }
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

    /// Keep a sent DM until the contact acknowledges `deliveryId`.
    public func trackAwaitingAck(id: String, channel: String, text: String, deliveryId: String, nextAttemptAt: Date) {
        ensureLoaded()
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
        records.removeAll { $0.deliveryId == deliveryId }
        persist()
    }

    public func remove(id: String) {
        ensureLoaded()
        records.removeAll { $0.id == id }
        evicted.removeAll { $0.id == id }
        persist()
    }

    public func clearAll() {
        records = []
        evicted = []
        loaded = true
        ChatEncryptedFileStore.remove(encryptedURL: encryptedFileURL)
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

    private func ensureLoaded() {
        guard !loaded else { return }
        loaded = true
        guard let data = ChatEncryptedFileStore.load(encryptedURL: encryptedFileURL),
              let decoded = try? JSONDecoder().decode([Record].self, from: data) else {
            return
        }
        evicted = decoded.filter { $0.delivery == "evicted" }
        records = decoded.filter { $0.delivery != "evicted" }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(evicted + records) else { return }
        ChatEncryptedFileStore.saveAsync(data, encryptedURL: encryptedFileURL)
    }
}
