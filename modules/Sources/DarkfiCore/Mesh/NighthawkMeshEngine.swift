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
    /// Tell the radio which identity is on a link.
    var identifyLink: ((String, Data) -> Void)?

    private let queueKey = DispatchSpecificKey<UInt8>()
    private var running = false
    private var localID = Data()
    private var routes = NighthawkMeshRoutes()
    private var liveLinks = Set<String>()
    private var lastPublishedPeers = 0
    private var assemblers: [String: NighthawkAttAssembler] = [:]
    private var held = NighthawkMeshHeldFrames()
    private var sessionWatch = NighthawkMeshSessionWatch()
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
        queue.async { self.shutDown(wiping: false) }
    }

    func wipe() {
        queue.async { self.shutDown(wiping: true) }
    }

    private func shutDown(wiping: Bool) {
        pump?.cancel()
        pump = nil
        running = false
        routes.removeAll()
        sessionWatch.removeAll()
        liveLinks.removeAll()
        assemblers.removeAll()
        held.removeAll()
        _ = NighthawkMeshABI.stop()
        if wiping {
            localID = Data()
            _ = NighthawkMeshABI.wipe()
        }
        publishPeerCount()
        publish("Mesh off")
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
            } else if linkID.hasPrefix("p:"), self.routes.meshID(of: linkID) == nil {
                self.introduce(to: linkID)
            }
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
            self.sessionWatch.forget(linkID: linkID)
            // The session goes on while another link to the same phone is up.
            if let meshID = self.routes.remove(linkID) { self.endSession(with: meshID) }
        }
    }

    private func endSession(with meshID: Data) {
        held.drop(recipient: meshID)
        sessionWatch.forget(meshID)
        meshID.withUnsafeBytes { raw in
            _ = NighthawkMeshABI.neighborDown(raw.bindMemory(to: UInt8.self).baseAddress)
        }
    }

    /// An iPhone cannot advertise its mesh id, so a phone that dials one does not know whom to
    /// greet. It says who it is instead, and the other side starts the handshake.
    private func introduce(to linkID: String) {
        guard running, let frame = NighthawkMeshFraming.announce(sender: Self.readPeerID(), now: Date()) else { return }
        sendFrame?(linkID, frame)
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
                let announce = frame.count > 3 && frame[3] == NighthawkMeshFraming.announceType
                self.bind(linkID, meshID: hint.sender, handshake: announce)
                if self.sessionWatch.lostByPeer(hint.sender, on: linkID, frame: frame, now: Date()) {
                    hint.sender.withUnsafeBytes { raw in
                        _ = NighthawkMeshABI.neighborDown(raw.bindMemory(to: UInt8.self).baseAddress)
                    }
                }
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
        // Anyone nearby can send a frame in another phone's name. It must not end a link in use.
        let current = routes.counterpart(of: linkID, meshID: meshID)
        if let current, sessionWatch.isActive(meshID, on: current, now: Date()) { return }
        let previous = routes.meshID(of: linkID)
        if let previous, previous != meshID, let gone = routes.remove(linkID) {
            endSession(with: gone)
        }
        let change = routes.bind(linkID, meshID: meshID)
        if case let .replaced(stale) = change {
            liveLinks.remove(stale)
            publishPeerCount()
            updatePump()
            assemblers.removeValue(forKey: stale)
            endSession(with: meshID)
            retireLink?(stale)
        }
        if previous != meshID { identifyLink?(linkID, meshID) }
        // For a second link to the same phone the engine ignores this while a session is up.
        if handshake && previous != meshID && running { startHandshake(with: meshID) }
    }

    /// Starts a handshake with every linked neighbor that has no session. The engine ignores this
    /// for the others. A handshake frame can get lost, and nothing else would try again while the
    /// link is up. The engine also takes a new identity every few hours, which ends its sessions
    /// but not the links.
    private func checkSessions() {
        let current = Self.readPeerID()
        if current.count == NighthawkMeshFraming.senderLength { localID = current }
        // Any input makes the engine drop handshakes that timed out, also input that it rejects.
        var nudge: UInt8 = 0
        _ = NighthawkMeshABI.ingest(&nudge, 1)
        for meshID in routes.meshIDs { startHandshake(with: meshID) }
    }

    private func startHandshake(with meshID: Data) {
        meshID.withUnsafeBytes { raw in
            _ = NighthawkMeshABI.neighborUp(raw.bindMemory(to: UInt8.self).baseAddress)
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
        if ticks % 40 == 0 { checkSessions() }
        if ticks % 60 == 0 {
            // Building the GCS sync filter is wasted work with no BLE link to send it on.
            if !liveLinks.isEmpty { _ = NighthawkMeshABI.requestDagSync() }
            refreshStatus()
        }
        flush()
    }

    private func flush() {
        while held.hasRoom, let frame = Self.popOutbound() {
            held.append(frame, now: Date())
        }
        held.flush(now: Date()) { frame in
            guard let hint = NighthawkMeshFraming.hint(frame) else { return true }
            guard let recipient = hint.recipient else {
                liveLinks.forEach { sendFrame?($0, frame) }
                return !liveLinks.isEmpty
            }
            guard let linkID = routes.link(to: recipient), liveLinks.contains(linkID) else { return false }
            sendFrame?(linkID, frame)
            return true
        }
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
