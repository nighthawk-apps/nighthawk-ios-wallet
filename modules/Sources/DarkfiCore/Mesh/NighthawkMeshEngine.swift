import Foundation

/// C ABI from `mesh/abi.rs`. Kept out of the UniFFI header so a bindgen
/// refresh does not drop the symbols.
private enum NighthawkMeshABI {
    @_silgen_name("nh_mesh_start")
    static func start() -> Int32

    @_silgen_name("nh_mesh_stop")
    static func stop() -> Int32

    @_silgen_name("nh_mesh_set_gateway_eligible")
    static func setGatewayEligible(_ optIn: Int32) -> Int32

    @_silgen_name("nh_mesh_set_os_power_state")
    static func setPower(_ foreground: Int32, _ charging: Int32, _ unmetered: Int32) -> Int32

    @_silgen_name("nh_mesh_ingest_link_bytes")
    static func ingest(_ ptr: UnsafePointer<UInt8>?, _ len: Int32) -> Int32

    @_silgen_name("nh_mesh_pop_outbound")
    static func popOutbound(_ ptr: UnsafeMutablePointer<UInt8>?, _ cap: Int32) -> Int32

    @_silgen_name("nh_mesh_status")
    static func status(_ ptr: UnsafeMutablePointer<UInt8>?, _ cap: Int32) -> Int32

    @_silgen_name("nh_mesh_peer_id")
    static func peerID(_ ptr: UnsafeMutablePointer<UInt8>?, _ cap: Int32) -> Int32

    @_silgen_name("nh_mesh_request_dag_sync")
    static func requestDagSync() -> Int32

    @_silgen_name("nh_mesh_neighbor_up")
    static func neighborUp(_ dest: UnsafePointer<UInt8>?) -> Int32

    @_silgen_name("nh_mesh_neighbor_down")
    static func neighborDown(_ dest: UnsafePointer<UInt8>?) -> Int32

    @_silgen_name("nh_mesh_wipe")
    static func wipe() -> Int32

    @_silgen_name("nh_mesh_publish_dag")
    static func publishDag(_ ptr: UnsafePointer<UInt8>?, _ len: Int32) -> Int32

    @_silgen_name("nh_mesh_pop_inbound_event")
    static func popInboundEvent(
        _ idOut: UnsafeMutablePointer<UInt8>?,
        _ ptr: UnsafeMutablePointer<UInt8>?,
        _ cap: Int32
    ) -> Int32

    @_silgen_name("nh_mesh_pop_events_json")
    static func popEventsJson(_ ptr: UnsafeMutablePointer<UInt8>?, _ cap: Int32) -> Int32

    @_silgen_name("nh_mesh_last_gateway_peer")
    static func lastGatewayPeer(_ ptr: UnsafeMutablePointer<UInt8>?, _ cap: Int32) -> Int32

    @_silgen_name("nh_mesh_pump_gateway")
    static func pumpGateway() -> Int32

    @_silgen_name("nh_mesh_submit_lwd_ctrl")
    static func submitLwdCtrl(
        _ dest: UnsafePointer<UInt8>?,
        _ method: UnsafePointer<CChar>?,
        _ body: UnsafePointer<UInt8>?,
        _ bodyLen: Int32,
        _ corrOut: UnsafeMutablePointer<UInt8>?
    ) -> Int32

    @_silgen_name("nh_mesh_submit_bulk_join")
    static func submitBulkJoin(
        _ dest: UnsafePointer<UInt8>?,
        _ corrOut: UnsafeMutablePointer<UInt8>?
    ) -> Int32

    // swiftlint:disable function_parameter_count
    @_silgen_name("nh_mesh_submit_bulk_offer")
    static func submitBulkOffer(
        _ dest: UnsafePointer<UInt8>?,
        _ kind: Int32,
        _ port: Int32,
        _ ssid: UnsafePointer<CChar>?,
        _ psk: UnsafePointer<UInt8>?,
        _ pskLen: Int32,
        _ sessionId: UnsafePointer<UInt8>?
    ) -> Int32
    // swiftlint:enable function_parameter_count

    @_silgen_name("nh_mesh_set_bulk_tcp")
    static func setBulkTcp(_ host: UnsafePointer<CChar>?, _ port: Int32) -> Int32

    @_silgen_name("nh_mesh_record_bulk_bytes")
    static func recordBulkBytes(_ count: UInt64) -> Int32

    @_silgen_name("nh_mesh_pin_peer_key")
    static func pinPeerKey(_ staticPublic: UnsafePointer<UInt8>?, _ len: Int32) -> Int32

    @_silgen_name("nh_mesh_unpin_peer_key")
    static func unpinPeerKey(_ staticPublic: UnsafePointer<UInt8>?, _ len: Int32) -> Int32

    @_silgen_name("nh_mesh_clear_pinned_peers")
    static func clearPinnedPeers() -> Int32

    @_silgen_name("nh_mesh_set_require_pinned_control")
    static func setRequirePinnedControl(_ required: Int32) -> Int32
}

/// Decoded inbound mesh event popped from `nh_mesh_pop_inbound_event`.
public struct NighthawkMeshInboundEvent: Equatable, Sendable {
    public let eventID: Data
    public let body: Data

    public init(eventID: Data, body: Data) {
        self.eventID = eventID
        self.body = body
    }
}

/// Engine-queue owner of protocol state. BitChat's rule: this queue never
/// sync-waits on the radio queue, and the radio never sync-waits on this one.
final class NighthawkMeshEngine: @unchecked Sendable {
    let queue = DispatchQueue(label: "nh.mesh.engine")
    var sendFrame: ((String, Data) -> Void)?
    /// Disconnect a Bluetooth address that this mesh identity has replaced.
    var retireLink: ((String) -> Void)?

    private let queueKey = DispatchSpecificKey<UInt8>()
    private var running = false
    private var localID = Data()
    private var linkToMesh: [String: Data] = [:]
    private var meshToLink: [String: String] = [:]
    private var liveLinks = Set<String>()
    private var lastPublishedPeers = 0
    private var assemblers: [String: NighthawkAttAssembler] = [:]
    private var held: [Data] = []
    private var pump: DispatchSourceTimer?
    private var ticks = 0
    private(set) var statusLine = "Mesh off"

    init() {
        queue.setSpecific(key: queueKey, value: 1)
    }

    func start(foreground: Bool, charging: Bool) {
        queue.async {
            guard !self.running else {
                self.applyPower(foreground: foreground, charging: charging)
                return
            }
            guard NighthawkMeshABI.start() == 0 else {
                self.publish("Mesh engine failed to start")
                return
            }
            _ = NighthawkMeshABI.setGatewayEligible(0)
            self.running = true
            self.localID = Self.readPeerID()
            self.applyPower(foreground: foreground, charging: charging)
            self.publish("Mesh on")
            self.updatePump()
        }
    }

    func stop() {
        queue.async {
            self.pump?.cancel()
            self.pump = nil
            self.running = false
            self.linkToMesh.removeAll()
            self.meshToLink.removeAll()
            self.liveLinks.removeAll()
            self.assemblers.removeAll()
            self.held.removeAll()
            _ = NighthawkMeshABI.stop()
            self.publishPeerCount()
            self.publish("Mesh off")
        }
    }

    func wipe() {
        queue.async {
            self.pump?.cancel()
            self.pump = nil
            self.running = false
            self.linkToMesh.removeAll()
            self.meshToLink.removeAll()
            self.liveLinks.removeAll()
            self.assemblers.removeAll()
            self.held.removeAll()
            self.localID = Data()
            _ = NighthawkMeshABI.stop()
            _ = NighthawkMeshABI.wipe()
            self.publishPeerCount()
            self.publish("Mesh off")
        }
    }

    func setPower(foreground: Bool, charging: Bool) {
        queue.async { self.applyPower(foreground: foreground, charging: charging) }
    }

    func linkReady(_ linkID: String, advertisedMeshID: Data?) {
        queue.async {
            self.liveLinks.insert(linkID)
            self.publishPeerCount()
            if let advertisedMeshID, advertisedMeshID.count == NighthawkMeshFraming.senderLength {
                self.bind(linkID, meshID: advertisedMeshID, handshake: true)
            }
            // Presence is handshake-only in mesh/engine.rs (announce is a
            // no-op); flush any frames already queued for this link.
            if self.running {
                self.flush()
            }
            self.updatePump()
        }
    }

    func linkDown(_ linkID: String) {
        queue.async {
            self.liveLinks.remove(linkID)
            self.publishPeerCount()
            self.updatePump()
            self.assemblers.removeValue(forKey: linkID)
            if let meshID = self.linkToMesh.removeValue(forKey: linkID) {
                let hex = NighthawkMeshFraming.hex(meshID)
                // A newer radio for this identity already replaced this link.
                guard self.meshToLink[hex] == linkID else { return }
                self.meshToLink.removeValue(forKey: hex)
                meshID.withUnsafeBytes { raw in
                    _ = NighthawkMeshABI.neighborDown(raw.bindMemory(to: UInt8.self).baseAddress)
                }
            }
        }
    }

    func ingest(linkID: String, chunk: Data) {
        queue.async {
            guard self.running else { return }
            let assembler = self.assemblers[linkID] ?? NighthawkAttAssembler()
            self.assemblers[linkID] = assembler
            for frame in assembler.ingest(chunk) {
                guard let hint = NighthawkMeshFraming.hint(frame) else { continue }
                // Handshake only from an announce. A Noise handshake must be
                // ingested as the responder; neighbor_up here would open a
                // second session and drop the peer's reply.
                let announce = frame.count > 3 && frame[3] == 0xA1
                self.bind(linkID, meshID: hint.sender, handshake: announce)
                frame.withUnsafeBytes { raw in
                    guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return }
                    _ = NighthawkMeshABI.ingest(base, Int32(frame.count))
                }
            }
            self.flush()
        }
    }

    private func bind(_ linkID: String, meshID: Data, handshake: Bool) {
        guard meshID.count == NighthawkMeshFraming.senderLength else { return }
        if meshID == localID { return }
        let hex = NighthawkMeshFraming.hex(meshID)
        let previous = linkToMesh[linkID]
        let stale = meshToLink[hex]
        linkToMesh[linkID] = meshID
        meshToLink[hex] = linkID
        if let stale, stale != linkID {
            // Newest connection wins. The older address is no longer advertised.
            liveLinks.remove(stale)
            publishPeerCount()
            updatePump()
            linkToMesh.removeValue(forKey: stale)
            assemblers.removeValue(forKey: stale)
            meshID.withUnsafeBytes { raw in
                _ = NighthawkMeshABI.neighborDown(raw.bindMemory(to: UInt8.self).baseAddress)
            }
            retireLink?(stale)
        }
        let learned = previous != meshID || stale != nil && stale != linkID
        if handshake && learned && running {
            meshID.withUnsafeBytes { raw in
                _ = NighthawkMeshABI.neighborUp(raw.bindMemory(to: UInt8.self).baseAddress)
            }
        }
    }

    private func applyPower(foreground: Bool, charging: Bool) {
        guard running else { return }
        _ = NighthawkMeshABI.setPower(foreground ? 1 : 0, charging ? 1 : 0, 0)
    }

    /// Engine queue. The repeating flush runs only while a BLE link can carry
    /// frames: DarkIRC gossip lands in the Rust outbound queue without a
    /// callback, so it must be polled while links exist. With no links,
    /// unsent frames stay queued (Rust outbound + `held`) and `linkReady`
    /// flushes them, so the radio-idle engine does not wake 4x a second.
    private func updatePump() {
        if running && !liveLinks.isEmpty {
            if pump == nil { startPump() }
        } else if let timer = pump {
            timer.cancel()
            pump = nil
            ticks = 0
            if running { refreshStatus() }
        }
    }

    private func startPump() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 0.25, repeating: 0.25)
        timer.setEventHandler { [weak self] in
            self?.tick()
        }
        timer.resume()
        pump = timer
    }

    private func tick() {
        guard running else { return }
        ticks += 1
        if ticks % 60 == 0 {
            // Building the GCS sync filter is wasted work with no BLE link to send it on.
            if !liveLinks.isEmpty { _ = NighthawkMeshABI.requestDagSync() }
            refreshStatus()
        }
        flush()
    }

    private func flush() {
        while held.count < 64 {
            guard let frame = Self.popOutbound() else { break }
            held.append(frame)
        }
        var keep: [Data] = []
        for frame in held {
            guard let hint = NighthawkMeshFraming.hint(frame) else { continue }
            if let recipient = hint.recipient {
                let hex = NighthawkMeshFraming.hex(recipient)
                if let linkID = meshToLink[hex], liveLinks.contains(linkID) {
                    sendFrame?(linkID, frame)
                } else {
                    keep.append(frame)
                }
            } else if liveLinks.isEmpty {
                keep.append(frame)
            } else {
                for linkID in liveLinks {
                    sendFrame?(linkID, frame)
                }
            }
        }
        held = keep
    }

    private func refreshStatus() {
        var buf = [UInt8](repeating: 0, count: 512)
        let byteCount = buf.withUnsafeMutableBytes { raw -> Int32 in
            NighthawkMeshABI.status(raw.bindMemory(to: UInt8.self).baseAddress, Int32(raw.count))
        }
        guard byteCount > 0 else { return }
        let text = String(bytes: buf.prefix(Int(byteCount)), encoding: .utf8) ?? "Mesh on"
        publish(text)
    }

    /// Engine queue. Publishes only when the ready-link count changes.
    private func publishPeerCount() {
        let count = liveLinks.count
        guard count != lastPublishedPeers else { return }
        lastPublishedPeers = count
        Task { @MainActor in
            NighthawkMeshController.shared.notePeerCount(count)
        }
    }

    private func publish(_ text: String) {
        statusLine = text
        let line = text
        Task { @MainActor in
            NighthawkMeshController.shared.noteStatus(line)
        }
    }

    private static func readPeerID() -> Data {
        var buf = [UInt8](repeating: 0, count: 8)
        let byteCount = buf.withUnsafeMutableBytes { raw -> Int32 in
            NighthawkMeshABI.peerID(raw.bindMemory(to: UInt8.self).baseAddress, Int32(raw.count))
        }
        guard byteCount == 8 else { return Data() }
        return Data(buf)
    }

    private static func popOutbound() -> Data? {
        var cap = 2048
        var buf = [UInt8](repeating: 0, count: cap)
        var byteCount = buf.withUnsafeMutableBytes { raw -> Int32 in
            NighthawkMeshABI.popOutbound(raw.bindMemory(to: UInt8.self).baseAddress, Int32(cap))
        }
        if byteCount == -3 {
            cap = 70_000
            buf = [UInt8](repeating: 0, count: cap)
            byteCount = buf.withUnsafeMutableBytes { raw -> Int32 in
                NighthawkMeshABI.popOutbound(raw.bindMemory(to: UInt8.self).baseAddress, Int32(cap))
            }
        }
        guard byteCount > 0 else { return nil }
        return Data(buf.prefix(Int(byteCount)))
    }
}

// MARK: - Mesh C ABI operations
extension NighthawkMeshEngine {
    @discardableResult
    static func publishDag(_ bytes: Data) -> Bool {
        bytes.withUnsafeBytes { raw in
            guard let base = raw.bindMemory(to: UInt8.self).baseAddress else { return false }
            return NighthawkMeshABI.publishDag(base, Int32(bytes.count)) == 0
        }
    }

    static func popInboundEvent() -> NighthawkMeshInboundEvent? {
        var eventID = [UInt8](repeating: 0, count: 16)
        var cap = 4096
        var buf = [UInt8](repeating: 0, count: cap)
        var byteCount = eventID.withUnsafeMutableBytes { idRaw in
            buf.withUnsafeMutableBytes { bodyRaw -> Int32 in
                NighthawkMeshABI.popInboundEvent(
                    idRaw.bindMemory(to: UInt8.self).baseAddress,
                    bodyRaw.bindMemory(to: UInt8.self).baseAddress,
                    Int32(cap)
                )
            }
        }
        if byteCount == -3 {
            cap = 70_000
            buf = [UInt8](repeating: 0, count: cap)
            byteCount = eventID.withUnsafeMutableBytes { idRaw in
                buf.withUnsafeMutableBytes { bodyRaw -> Int32 in
                    NighthawkMeshABI.popInboundEvent(
                        idRaw.bindMemory(to: UInt8.self).baseAddress,
                        bodyRaw.bindMemory(to: UInt8.self).baseAddress,
                        Int32(cap)
                    )
                }
            }
        }
        guard byteCount > 0 else { return nil }
        return NighthawkMeshInboundEvent(
            eventID: Data(eventID),
            body: Data(buf.prefix(Int(byteCount)))
        )
    }

    static func popEventsJSON() -> String? {
        var cap = 4096
        var buf = [UInt8](repeating: 0, count: cap)
        var byteCount = buf.withUnsafeMutableBytes { raw -> Int32 in
            NighthawkMeshABI.popEventsJson(raw.bindMemory(to: UInt8.self).baseAddress, Int32(cap))
        }
        if byteCount == -3 {
            cap = 65_536
            buf = [UInt8](repeating: 0, count: cap)
            byteCount = buf.withUnsafeMutableBytes { raw -> Int32 in
                NighthawkMeshABI.popEventsJson(raw.bindMemory(to: UInt8.self).baseAddress, Int32(cap))
            }
        }
        guard byteCount > 0 else { return nil }
        return String(bytes: buf.prefix(Int(byteCount)), encoding: .utf8)
    }

    static func lastGatewayPeer() -> Data? {
        var buf = [UInt8](repeating: 0, count: 8)
        let byteCount = buf.withUnsafeMutableBytes { raw -> Int32 in
            NighthawkMeshABI.lastGatewayPeer(raw.bindMemory(to: UInt8.self).baseAddress, Int32(raw.count))
        }
        guard byteCount == 8 else { return nil }
        return Data(buf)
    }

    @discardableResult
    static func pumpGateway() -> Bool {
        NighthawkMeshABI.pumpGateway() == 0
    }

    static func submitLwdCtrl(dest: Data, method: String, body: Data) -> Data? {
        guard dest.count == NighthawkMeshFraming.senderLength else { return nil }
        var corr = [UInt8](repeating: 0, count: 16)
        let resultCode: Int32 = dest.withUnsafeBytes { destRaw in
            method.withCString { methodCStr in
                body.withUnsafeBytes { bodyRaw in
                    corr.withUnsafeMutableBytes { corrRaw in
                        NighthawkMeshABI.submitLwdCtrl(
                            destRaw.bindMemory(to: UInt8.self).baseAddress,
                            methodCStr,
                            body.isEmpty ? nil : bodyRaw.bindMemory(to: UInt8.self).baseAddress,
                            Int32(body.count),
                            corrRaw.bindMemory(to: UInt8.self).baseAddress
                        )
                    }
                }
            }
        }
        return resultCode == 0 ? Data(corr) : nil
    }

    static func submitBulkJoin(dest: Data) -> Data? {
        guard dest.count == NighthawkMeshFraming.senderLength else { return nil }
        var corr = [UInt8](repeating: 0, count: 16)
        let resultCode: Int32 = dest.withUnsafeBytes { destRaw in
            corr.withUnsafeMutableBytes { corrRaw in
                NighthawkMeshABI.submitBulkJoin(
                    destRaw.bindMemory(to: UInt8.self).baseAddress,
                    corrRaw.bindMemory(to: UInt8.self).baseAddress
                )
            }
        }
        return resultCode == 0 ? Data(corr) : nil
    }

    struct BulkOfferParams {
        let dest: Data
        let kind: UInt8
        let port: UInt16
        let ssid: String
        let psk: Data
        let sessionID: Data
    }

    @discardableResult
    static func submitBulkOffer(_ params: BulkOfferParams) -> Bool {
        guard params.dest.count == NighthawkMeshFraming.senderLength,
              params.sessionID.count == 16 else { return false }
        let resultCode: Int32 = params.dest.withUnsafeBytes { destRaw in
            params.ssid.withCString { ssidCStr in
                params.psk.withUnsafeBytes { pskRaw in
                    params.sessionID.withUnsafeBytes { sidRaw in
                        NighthawkMeshABI.submitBulkOffer(
                            destRaw.bindMemory(to: UInt8.self).baseAddress,
                            Int32(params.kind),
                            Int32(params.port),
                            ssidCStr,
                            params.psk.isEmpty ? nil : pskRaw.bindMemory(to: UInt8.self).baseAddress,
                            Int32(params.psk.count),
                            sidRaw.bindMemory(to: UInt8.self).baseAddress
                        )
                    }
                }
            }
        }
        return resultCode == 0
    }

    @discardableResult
    static func setBulkTcp(host: String?, port: UInt16) -> Bool {
        guard let host, !host.isEmpty, port > 0 else {
            return NighthawkMeshABI.setBulkTcp(nil, 0) == 0
        }
        return host.withCString { cstr in
            NighthawkMeshABI.setBulkTcp(cstr, Int32(port)) == 0
        }
    }

    static func recordBulkBytes(_ count: UInt64) -> Bool {
        NighthawkMeshABI.recordBulkBytes(count) == 1
    }

    @discardableResult
    static func pinPeerKey(_ staticPublic: Data) -> Bool {
        guard staticPublic.count == 32 else { return false }
        return staticPublic.withUnsafeBytes { raw in
            NighthawkMeshABI.pinPeerKey(raw.bindMemory(to: UInt8.self).baseAddress, 32) == 1
        }
    }

    @discardableResult
    static func unpinPeerKey(_ staticPublic: Data) -> Bool {
        guard staticPublic.count == 32 else { return false }
        return staticPublic.withUnsafeBytes { raw in
            NighthawkMeshABI.unpinPeerKey(raw.bindMemory(to: UInt8.self).baseAddress, 32) == 1
        }
    }

    static func clearPinnedPeers() {
        _ = NighthawkMeshABI.clearPinnedPeers()
    }

    static func setRequirePinnedControl(_ required: Bool) {
        _ = NighthawkMeshABI.setRequirePinnedControl(required ? 1 : 0)
    }
}
