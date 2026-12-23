//
//  SentTransactionTimes.swift
//
//  When this phone sent a transaction. `DrkTransactionRecord.timestampUnix`
//  has the block time once the transaction is mined; until then this is the
//  only time there is.
//

import Foundation

enum SentTransactionTimes {
    private static let lock = NSLock()
    private static var times: [String: TimeInterval]?

    static func time(of txHash: String) -> TimeInterval? {
        lock.lock()
        defer { lock.unlock() }
        return load()[txHash]
    }

    static func note(txHash: String, sentAt: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        var all = load()
        all[txHash] = sentAt
        times = all
        guard let data = try? JSONEncoder().encode(all) else { return }
        try? FileManager.default.createDirectory(
            at: file().deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: file(), options: .atomic)
    }

    /// A wiped wallet must not leave its times to the next one.
    static func reset() {
        lock.lock()
        defer { lock.unlock() }
        times = [:]
        try? FileManager.default.removeItem(at: file())
    }

    private static func load() -> [String: TimeInterval] {
        if let times { return times }
        let stored = (try? Data(contentsOf: file()))
            .flatMap { try? JSONDecoder().decode([String: TimeInterval].self, from: $0) } ?? [:]
        times = stored
        return stored
    }

    private static func file() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return docs.appendingPathComponent("darkfi_cache/tx_timestamps.json")
    }
}
