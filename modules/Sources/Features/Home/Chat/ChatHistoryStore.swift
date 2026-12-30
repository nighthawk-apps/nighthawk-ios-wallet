import Foundation
import Models

/// Capped on-disk chat history (AES-GCM encrypted at rest) so a reconnect does not wipe the thread.
public enum ChatHistoryStore {
    struct Snapshot {
        var channels: [String: [Chat.State.Message]]
        var dms: [String: [Chat.State.Message]]
        var ids: Set<String>
        var readMarks: [String: Chat.State.ReadMark]
    }

    private struct FileModel: Codable {
        var channels: [String: [Line]]
        var dms: [String: [Line]]
        /// Missing in files from before the marks.
        var readMarks: [String: Chat.State.ReadMark]?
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

    static let maxPerThread = 200

    /// DarkIRC replays its whole history at every start. What a full thread has already let go
    /// would come back below its newest messages, and look new.
    static func wasTrimmed(_ message: Chat.State.Message, from kept: [Chat.State.Message]) -> Bool {
        guard kept.count >= maxPerThread, let oldest = kept.map(\.timestamp).min() else { return false }
        return message.timestamp < oldest
    }

    /// The newest messages of a thread; a busy channel would otherwise grow until the app is closed.
    static func capped(_ messages: [Chat.State.Message]) -> [Chat.State.Message] {
        messages.count > maxPerThread ? Array(messages.suffix(maxPerThread)) : messages
    }

    static func load() -> Snapshot {
        load(encryptedURL: encryptedFileURL)
    }

    static func load(encryptedURL: URL) -> Snapshot {
        let decode = { (data: Data) in try? JSONDecoder().decode(FileModel.self, from: data) }
        let contents = ChatEncryptedFileStore.loadOrSetAside(encryptedURL: encryptedURL) { decode($0) != nil }
        writer.setLocked(contents == .locked)
        guard case let .readable(data?) = contents, let model = decode(data) else {
            return Snapshot(channels: [:], dms: [:], ids: [], readMarks: [:])
        }
        let channels = model.channels.mapValues {
            $0.map(message).filter { !NhCallSignal.isCall($0.content) && !ChatWalletFrames.isClueKeyFrame($0.content) }
        }
        let dms = model.dms.mapValues {
            $0.map(message).filter { !NhCallSignal.isCall($0.content) && !ChatWalletFrames.isClueKeyFrame($0.content) }
        }
        var ids = Set<String>()
        for lines in channels.values { ids.formUnion(lines.map { ChatWalletFrames.canonicalDedupEventId($0.id) }) }
        for lines in dms.values { ids.formUnion(lines.map { ChatWalletFrames.canonicalDedupEventId($0.id) }) }
        return Snapshot(channels: channels, dms: dms, ids: ids, readMarks: model.readMarks ?? [:])
    }

    /// Called from the reducer on every message. Only captures the (copy-on-write) dictionaries;
    /// trimming, encoding, encryption, and the file write all run on `ChatEncryptedFileStore.diskQueue`.
    /// A burst coalesces: each snapshot is the full history, so only the newest pending one is written.
    static func save(
        channels: [String: [Chat.State.Message]],
        dms: [String: [Chat.State.Message]],
        readMarks: [String: Chat.State.ReadMark]
    ) {
        guard writer.stage(Pending(channels: channels, dms: dms, readMarks: readMarks)) else { return }
        ChatEncryptedFileStore.diskQueue.async { drainPending() }
    }

    private static let writer = PendingWriter()

    /// The history could not be read at the last `load()`. What the app shows is then not all of it,
    /// so nothing is saved until a `load()` succeeds.
    static var isLocked: Bool { writer.locked }

    private struct Pending {
        var channels: [String: [Chat.State.Message]]
        var dms: [String: [Chat.State.Message]]
        var readMarks: [String: Chat.State.ReadMark]
    }

    /// Holds at most one unwritten snapshot. `stage` returns true when a drain must be scheduled.
    private final class PendingWriter: @unchecked Sendable {
        private let lock = NSLock()
        private var pending: Pending?
        private var drainScheduled = false
        private var isLocked = false

        var locked: Bool {
            lock.lock()
            defer { lock.unlock() }
            return isLocked
        }

        func setLocked(_ locked: Bool) {
            lock.lock()
            isLocked = locked
            if locked { pending = nil }
            lock.unlock()
        }

        func stage(_ snapshot: Pending) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            if isLocked { return false }
            pending = snapshot
            if drainScheduled { return false }
            drainScheduled = true
            return true
        }

        func take() -> Pending? {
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
            isLocked = false
            lock.unlock()
        }
    }

    /// Runs on `diskQueue`. A save that lands after `take()` schedules its own drain.
    private static func drainPending() {
        guard let snapshot = writer.take() else { return }
        let model = FileModel(
            channels: snapshot.channels.mapValues { trimmed($0) },
            dms: snapshot.dms.mapValues { trimmed($0) },
            readMarks: snapshot.readMarks
        )
        guard let data = try? JSONEncoder().encode(model) else { return }
        ChatEncryptedFileStore.saveOnDiskQueue(data, encryptedURL: encryptedFileURL)
    }

    private static func trimmed(_ messages: [Chat.State.Message]) -> [Line] {
        Array(
            messages.filter {
                !NhCallSignal.isCall($0.content) && !ChatWalletFrames.isClueKeyFrame($0.content)
            }.suffix(maxPerThread)
        ).map(line)
    }

    public static func clearAll() {
        // A drain already queued ahead of the remove would write first; drop any newer unwritten snapshot.
        writer.discard()
        let dir = storageDir
        ChatEncryptedFileStore.remove(encryptedURL: encryptedFileURL)
        ChatEncryptedFileStore.removeQuarantined(for: encryptedFileURL)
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
