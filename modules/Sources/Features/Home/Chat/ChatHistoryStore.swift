import Foundation

/// Capped on-disk chat history (AES-GCM encrypted at rest) so a reconnect does not wipe the thread.
public enum ChatHistoryStore {
    struct Snapshot {
        var channels: [String: [Chat.State.Message]]
        var dms: [String: [Chat.State.Message]]
        var ids: Set<String>
    }

    private struct FileModel: Codable {
        var channels: [String: [Line]]
        var dms: [String: [Line]]
    }

    private struct Line: Codable {
        var id: String
        var sender: String
        var content: String
        var channel: String
        var timestamp: TimeInterval
        var isOutgoing: Bool
        var failedToDecrypt: Bool
    }

    private static var storageDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        var dir = base.appendingPathComponent("nighthawk-chat", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
        return dir
    }

    private static var encryptedFileURL: URL {
        storageDir.appendingPathComponent("chat_history_v1.enc")
    }

    private static var legacyPlaintextURL: URL {
        storageDir.appendingPathComponent("chat_history_v1.json")
    }

    static func load() -> Snapshot {
        guard let data = ChatEncryptedFileStore.load(
            encryptedURL: encryptedFileURL,
            legacyPlaintextURL: legacyPlaintextURL
        ),
              let model = try? JSONDecoder().decode(FileModel.self, from: data) else {
            return Snapshot(channels: [:], dms: [:], ids: [])
        }
        let channels = model.channels.mapValues { $0.map(message).filter { !NhCallSignal.isCall($0.content) } }
        let dms = model.dms.mapValues { $0.map(message).filter { !NhCallSignal.isCall($0.content) } }
        var ids = Set<String>()
        for lines in channels.values { ids.formUnion(lines.map(\.id)) }
        for lines in dms.values { ids.formUnion(lines.map(\.id)) }
        return Snapshot(channels: channels, dms: dms, ids: ids)
    }

    /// Called from the reducer on every message. Only captures the (copy-on-write) dictionaries;
    /// trimming, encoding, encryption, and the file write all run on `ChatEncryptedFileStore.diskQueue`.
    /// A burst coalesces: each snapshot is the full history, so only the newest pending one is written.
    static func save(channels: [String: [Chat.State.Message]], dms: [String: [Chat.State.Message]]) {
        guard writer.stage(channels: channels, dms: dms) else { return }
        ChatEncryptedFileStore.diskQueue.async { drainPending() }
    }

    private static let writer = PendingWriter()

    /// Holds at most one unwritten snapshot. `stage` returns true when a drain must be scheduled.
    private final class PendingWriter: @unchecked Sendable {
        private let lock = NSLock()
        private var pending: (channels: [String: [Chat.State.Message]], dms: [String: [Chat.State.Message]])?
        private var drainScheduled = false

        func stage(channels: [String: [Chat.State.Message]], dms: [String: [Chat.State.Message]]) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            pending = (channels, dms)
            if drainScheduled { return false }
            drainScheduled = true
            return true
        }

        func take() -> (channels: [String: [Chat.State.Message]], dms: [String: [Chat.State.Message]])? {
            lock.lock()
            defer { lock.unlock() }
            drainScheduled = false
            let next = pending
            pending = nil
            return next
        }

        func discard() {
            lock.lock()
            pending = nil
            lock.unlock()
        }
    }

    /// Runs on `diskQueue`. A save that lands after `take()` schedules its own drain.
    private static func drainPending() {
        guard let snapshot = writer.take() else { return }
        let model = FileModel(
            channels: snapshot.channels.mapValues { trimmed($0) },
            dms: snapshot.dms.mapValues { trimmed($0) }
        )
        guard let data = try? JSONEncoder().encode(model) else { return }
        ChatEncryptedFileStore.saveOnDiskQueue(data, encryptedURL: encryptedFileURL, legacyPlaintextURL: legacyPlaintextURL)
    }

    private static func trimmed(_ messages: [Chat.State.Message]) -> [Line] {
        Array(messages.filter { !NhCallSignal.isCall($0.content) }.suffix(200)).map(line)
    }

    public static func clearAll() {
        // A drain already queued ahead of the remove would write first; drop any newer unwritten snapshot.
        writer.discard()
        let dir = storageDir
        ChatEncryptedFileStore.remove(encryptedURL: encryptedFileURL, legacyPlaintextURL: legacyPlaintextURL)
        if let contents = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil),
           contents.isEmpty {
            try? FileManager.default.removeItem(at: dir)
        }
    }

    private static func line(_ message: Chat.State.Message) -> Line {
        Line(
            id: message.id,
            sender: message.sender,
            content: message.content,
            channel: message.channel,
            timestamp: message.timestamp.timeIntervalSince1970,
            isOutgoing: message.isOutgoing,
            failedToDecrypt: message.failedToDecrypt
        )
    }

    private static func message(_ line: Line) -> Chat.State.Message {
        Chat.State.Message(
            id: line.id,
            sender: line.sender,
            content: line.content,
            channel: line.channel,
            timestamp: Date(timeIntervalSince1970: line.timestamp),
            isOutgoing: line.isOutgoing,
            failedToDecrypt: line.failedToDecrypt
        )
    }
}
