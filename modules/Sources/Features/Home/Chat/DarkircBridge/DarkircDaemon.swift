//
//  DarkircDaemon.swift
//  stealth
//
//  Manages the embedded darkirc lifecycle on iOS.
//
//  Thin lifecycle manager that:
//    1. Calls into Rust FFI to start/stop the darkirc daemon
//    2. Exposes status for the UI
//    3. Requests a short UIKit background task on scene background
//
//  All P2P networking, DAG sync, message relay, and encryption
//  is handled by darkirc inside the Rust FFI library (UniFFI callback bridge —
//  there is no local IRC socket).
//

import DarkfiCore
import Foundation
import SubsonicClient
import UIKit

/// Status of the embedded darkirc node.
public enum EmbeddedDarkircNodeStatus: Equatable {
    case notUsed
    case starting
    case running
    case missingBinary
    case failed(String)

    /// Map from FFI status string to enum
    init(ffiStatus: String) {
        switch ffiStatus {
        case "not_running": self = .notUsed
        case "starting":    self = .starting
        case "running":     self = .running
        case "stopping":    self = .notUsed
        case "failed":      self = .failed("darkirc daemon failed")
        default:            self = .notUsed
        }
    }
}

/// Manages the embedded darkirc runtime for P2P IRC chat.
///
/// On iOS, darkirc is compiled as a Rust static library and runs in-process.
/// Incoming events arrive via UniFFI `DarkircEventCallback`; outgoing messages
/// go through `send_chat_message`.
public final class DarkircDaemonManager: @unchecked Sendable {
    public static let shared = DarkircDaemonManager()

    /// Extends execution briefly when the scene enters background (iOS ~30s max).
    private let lifecycleLock = NSLock()
    private let chatLock = NSLock()
    private var userStopGeneration: UInt64 = 0
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    /// `TransportHooks.onBackground()` was skipped because a call was live or ringing.
    private var transportBackgroundDeferred = false

    /// Returns the current status from the Rust FFI daemon.
    public var status: EmbeddedDarkircNodeStatus {
        EmbeddedDarkircNodeStatus(ffiStatus: darkircStatus())
    }

    /// Whether the darkirc runtime is available (always true — compiled into FFI).
    public var isBinaryAvailable: Bool { true }

    /// Config directory inside the app’s sandbox.
    public var configDirectory: URL {
        // swiftlint:disable:next force_unwrapping
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("darkirc", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Datastore path for the sled DB (event graph, DAG history).
    public var datastorePath: String {
        // swiftlint:disable:next force_unwrapping
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dbDir = docs.appendingPathComponent("darkirc_db", isDirectory: true)
        try? FileManager.default.createDirectory(at: dbDir, withIntermediateDirectories: true)
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        var mutableDir = dbDir
        try? mutableDir.setResourceValues(resourceValues)
        return dbDir.path
    }

    private init() {}

    /// Start the embedded darkirc runtime.
    ///
    /// Calls into Rust FFI `startDarkirc()` which spawns background threads for
    /// P2P networking and event-graph DAG sync. Incoming events are relayed to
    /// Swift through the supplied `DarkircEventCallback.on_message` bridge;
    /// outgoing messages go through `send_chat_message`.
    /// Returns immediately — DAG sync proceeds asynchronously.
    ///
    /// `transport` follows the app network. For Nym and Tor, `socksPort` is the
    /// local proxy that is already carrying traffic.
    public func start(
        callback: DarkircEventCallback? = nil,
        transport: DarkircTransport = .direct,
        socksPort: UInt16 = 0
    ) throws {
        let currentStatus = status
        guard currentStatus != .running && currentStatus != .starting else {
            return // Already running
        }

        try startDarkirc(datastorePath: datastorePath, transport: transport, socksPort: socksPort, callback: callback)
    }

    /// Stop the embedded darkirc runtime.
    public func stop() {
        try? stopDarkirc()
    }

    /// Posted when a setting changed that the node reads only at start.
    public static let restartRequested = Notification.Name("darkirc.restartRequested")

    /// Stop the node at once, so nothing more goes over the old route, and let Chat start it
    /// again with the new settings, or leave it off when the user switched it off.
    public func requestRestart() {
        requestRestart(generation: stopGeneration)
    }

    /// Captured when a restart is requested. A user stop after that point wins:
    /// the stale request neither stops a newer connection nor asks Chat to start.
    public func requestRestart(generation: UInt64) {
        chatLock.lock()
        guard generation == userStopGeneration else {
            chatLock.unlock()
            return
        }
        stop()
        chatLock.unlock()
        // Post outside the lock: NotificationCenter delivers to some observers synchronously.
        NotificationCenter.default.post(
            name: Self.restartRequested,
            object: nil,
            userInfo: [Self.stopGenerationKey: NSNumber(value: generation)]
        )
    }

    static let stopGenerationKey = "stopGeneration"

    public var stopGeneration: UInt64 {
        chatLock.lock()
        defer { chatLock.unlock() }
        return userStopGeneration
    }

    /// An explicit stop by the user, or a wallet wipe. Invalidates every earlier restart.
    public func stopByUser() {
        chatLock.lock()
        defer { chatLock.unlock() }
        userStopGeneration += 1
        stop()
    }

    private func checkRestartLocked(_ generation: UInt64?) throws {
        try Task.checkCancellation()
        if let generation, generation != userStopGeneration {
            throw CancellationError()
        }
    }

    func checkRestart(_ generation: UInt64?) throws {
        chatLock.lock()
        defer { chatLock.unlock() }
        try checkRestartLocked(generation)
    }

    private func stopForRestart(_ generation: UInt64?) throws {
        chatLock.lock()
        defer { chatLock.unlock() }
        try checkRestartLocked(generation)
        stop()
    }

    private func startForRestart(
        _ generation: UInt64?,
        callback: DarkircEventCallback,
        transport: DarkircTransport,
        socksPort: UInt16
    ) throws {
        chatLock.lock()
        defer { chatLock.unlock() }
        // The user can switch chat off while the old node stops.
        try checkRestartLocked(generation)
        // Not start: it does nothing when a node runs, and the caller would then wait for a node
        // that never got this callback.
        try startDarkirc(datastorePath: datastorePath, transport: transport, socksPort: socksPort, callback: callback)
    }

    /// Stop any in-flight start so a fresh `start(callback:)` can attach the bridge.
    ///
    /// If the daemon thread crashed without resetting `DAEMON_STATUS` (e.g. thread
    /// abort or stack overflow), the drain loop will time out (10s). In that case
    /// we proceed anyway — `start_darkirc()` will return a descriptive error if
    /// the status is truly stuck.
    public func restartForChat(
        callback: DarkircEventCallback,
        transport: DarkircTransport,
        socksPort: UInt16,
        stopGeneration generation: UInt64? = nil
    ) async throws {
        try stopForRestart(generation)
        for _ in 0..<40 {
            let status = darkircStatus()
            if status == "not_running" || status == "failed" {
                break
            }
            if status == "running" {
                try stopForRestart(generation)
            }
            try await Task.sleep(for: .milliseconds(250))
        }
        await DarkircCryptoStore.shared.registerAllWithRust()
        try startForRestart(generation, callback: callback, transport: transport, socksPort: socksPort)
    }

    // MARK: - App Lifecycle

    /// Call when the scene enters background. Requests a short UIKit background
    /// task so the in-process UniFFI darkirc threads can keep sockets alive for
    /// the OS-allowed grace window (~30s). Chat reconnects on resume via the
    /// Chat reducer's `scenePhaseChanged(.active)` (with a fresh event callback).
    public func handleBackgrounding() {
        TransportHooks.install()
        // Keep privacy transport and DarkIRC sockets active when ringing or in a live call.
        if !NhRtcMediaController.shared.hasActiveCall && !NighthawkSounds.isRinging {
            TransportHooks.onBackground()
        } else {
            lifecycleLock.lock()
            transportBackgroundDeferred = true
            lifecycleLock.unlock()
        }
        let beginTask: @MainActor () -> Void = { [weak self] in
            guard let self else { return }
            self.endBackgroundTaskOnMain()
            let id = UIApplication.shared.beginBackgroundTask(withName: "darkirc.backgroundExecution") { [weak self] in
                Task { @MainActor [weak self] in
                    self?.endBackgroundTaskOnMain()
                }
            }
            self.lifecycleLock.lock()
            self.backgroundTask = id
            self.lifecycleLock.unlock()
        }
        if Thread.isMainThread {
            MainActor.assumeIsolated { beginTask() }
        } else {
            Task { @MainActor in beginTask() }
        }
    }

    /// Call when the scene becomes active again — ends any outstanding background task.
    public func handleForegrounding() {
        lifecycleLock.lock()
        transportBackgroundDeferred = false
        lifecycleLock.unlock()
        TransportHooks.install()
        TransportHooks.onForeground()
        if Thread.isMainThread {
            MainActor.assumeIsolated { self.endBackgroundTaskOnMain() }
        } else {
            Task { @MainActor in self.endBackgroundTaskOnMain() }
        }
    }

    /// Call teardown hook: run the background transport hook skipped in `handleBackgrounding`
    /// if the call ended while the app is still in the background.
    public func callDidEnd() {
        lifecycleLock.lock()
        let deferred = transportBackgroundDeferred
        transportBackgroundDeferred = false
        lifecycleLock.unlock()
        guard deferred else { return }
        Task { @MainActor in
            guard UIApplication.shared.applicationState == .background,
                  !NhRtcMediaController.shared.hasActiveCall,
                  !NighthawkSounds.isRinging else { return }
            TransportHooks.onBackground()
        }
    }

    @MainActor
    private func endBackgroundTaskOnMain() {
        lifecycleLock.lock()
        let taskID = backgroundTask
        backgroundTask = .invalid
        lifecycleLock.unlock()
        guard taskID != .invalid else { return }
        UIApplication.shared.endBackgroundTask(taskID)
    }
}

/// Errors for darkirc daemon management.
public enum DarkircError: Error, LocalizedError {
    case missingBinary
    case launchFailed(String)

    public var errorDescription: String? {
        switch self {
        case .missingBinary:
            return "darkirc runtime not available in the Rust FFI library"
        case .launchFailed(let detail):
            return "Failed to start darkirc: \(detail)"
        }
    }
}
