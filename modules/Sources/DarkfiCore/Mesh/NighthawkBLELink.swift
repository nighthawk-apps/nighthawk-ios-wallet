import CoreBluetooth
import Foundation

/// The only CoreBluetooth type in the mesh stack. Dual central and
/// peripheral, confined to `bleQueue`. Modeled on BitChat's
/// BLE-ARCHITECTURE-V3 link layer: this type does not decode Nighthawk
/// packets. It reports link up, link down, and raw ATT bytes.
final class NighthawkBLELink: NSObject, @unchecked Sendable {
    /// A connected phone that is not usable by then is given up, so it cannot block its slot.
    static let setupTimeout: TimeInterval = 20
    /// CoreBluetooth does not confirm every cancelled connect.
    static let cancelTimeout: TimeInterval = 15

    let queue = DispatchQueue(label: "nh.mesh.ble")

    var onReady: ((String, Data?) -> Void)?
    var onBytes: ((String, Data) -> Void)?
    var onDown: ((String) -> Void)?

    private var central: CBCentralManager?
    private var peripheral: CBPeripheralManager?
    private var meshCharacteristic: CBMutableCharacteristic?
    private var started = false
    private var foreground = true

    private var peripherals: [UUID: CBPeripheral] = [:]
    private var characteristics: [UUID: CBCharacteristic] = [:]
    private var advertisedIDs: [UUID: Data] = [:]
    private var subscribed: [UUID: CBCentral] = [:]
    /// Centrals that asked for notifications. One that only wrote is in `subscribed` alone.
    private var notifying = Set<UUID>()
    private var pending: [String: NighthawkMeshSendQueue] = [:]
    private var peers = NighthawkMeshPeerTable()
    /// Identities with a working link, as the engine learned them.
    private var linkedMeshIDs: [String: Data] = [:]
    private var dialBackoff = NighthawkMeshDialBackoff()
    /// Peripherals we are disconnecting. Their late callbacks must not end a newer connection.
    private var cancelling: [UUID: (peripheral: CBPeripheral, since: Date)] = [:]
    /// Restored connections that were given up before Bluetooth was ready.
    private var cancelWhenOn: [CBPeripheral] = []
    private var setupAttempts: [UUID: Int] = [:]
    private var setupCounter = 0
    private var dutyTimer: DispatchSourceTimer?
    private var dutyGeneration = 0
    private var currentDuty: NighthawkMeshScanPolicy.Duty?
    private var scanAllowsDuplicates: Bool?

    private let service = CBUUID(string: NighthawkMeshFraming.serviceUUID)
    private let characteristicUUID = CBUUID(string: NighthawkMeshFraming.characteristicUUID)

    private var hasLinks: Bool { !characteristics.isEmpty || !subscribed.isEmpty }

    func start(foreground: Bool) {
        queue.async {
            self.foreground = foreground
            guard !self.started else {
                self.applyDuty()
                return
            }
            self.started = true
            self.central = CBCentralManager(
                delegate: self,
                queue: self.queue,
                options: [
                    CBCentralManagerOptionRestoreIdentifierKey: "nh.mesh.central",
                    CBCentralManagerOptionShowPowerAlertKey: true
                ]
            )
            self.peripheral = CBPeripheralManager(
                delegate: self,
                queue: self.queue,
                options: [CBPeripheralManagerOptionRestoreIdentifierKey: "nh.mesh.peripheral"]
            )
        }
    }

    func stop() {
        queue.async {
            self.started = false
            self.cancelDuty()
            self.stopScan()
            for peripheral in self.peripherals.values {
                self.cancel(peripheral)
            }
            if let manager = self.peripheral, manager.state == .poweredOn {
                manager.stopAdvertising()
                manager.removeAllServices()
            }
            self.peripherals.removeAll()
            self.characteristics.removeAll()
            self.advertisedIDs.removeAll()
            self.subscribed.removeAll()
            self.notifying.removeAll()
            self.pending.removeAll()
            self.linkedMeshIDs.removeAll()
            self.setupAttempts.removeAll()
            self.cancelling.removeAll()
            self.cancelWhenOn.removeAll()
            self.dialBackoff.clear()
            self.peers.clear()
            self.central = nil
            self.peripheral = nil
            self.meshCharacteristic = nil
        }
    }

    func setForeground(_ foreground: Bool) {
        queue.async {
            self.foreground = foreground
            if self.started { self.applyDuty() }
        }
    }

    /// Drop a Bluetooth address that a newer connection to the same identity replaced.
    func retire(linkID: String) {
        queue.async { self.drop(linkID: linkID) }
    }

    /// The engine learned who is on `linkID`, so another address of that phone needs no dial.
    func noteMeshID(_ meshID: Data, linkID: String) {
        queue.async {
            guard self.isOpen(linkID) else { return }
            self.linkedMeshIDs[linkID] = meshID
            self.refreshScan()
        }
    }

    func write(linkID: String, frame: Data) {
        queue.async {
            guard self.isOpen(linkID) else { return }
            let cap = self.payloadCap(linkID)
            let chunks = NighthawkMeshFraming.chunks(frame: frame, attPayload: cap)
            guard !chunks.isEmpty else { return }
            self.pending[linkID, default: NighthawkMeshSendQueue()].append(chunks)
            self.drain(linkID)
        }
    }

    /// Nothing drains or forgets the queue of a link that is already gone.
    private func isOpen(_ linkID: String) -> Bool {
        guard let uuid = Self.uuid(linkID) else { return false }
        return linkID.hasPrefix("p:") ? peripherals[uuid] != nil : subscribed[uuid] != nil
    }

    private func payloadCap(_ linkID: String) -> Int {
        guard let uuid = Self.uuid(linkID) else { return NighthawkMeshFraming.defaultFragmentBytes }
        if linkID.hasPrefix("p:"), let peripheral = peripherals[uuid] {
            return max(
                NighthawkMeshFraming.minAttPayload,
                peripheral.maximumWriteValueLength(for: .withoutResponse)
            )
        }
        if linkID.hasPrefix("c:"), let central = subscribed[uuid] {
            return max(NighthawkMeshFraming.minAttPayload, central.maximumUpdateValueLength)
        }
        return NighthawkMeshFraming.defaultFragmentBytes
    }

    private static func uuid(_ linkID: String) -> UUID? {
        UUID(uuidString: String(linkID.dropFirst(2)))
    }

    private func linkID(peripheral: CBPeripheral) -> String {
        "p:\(peripheral.identifier.uuidString)"
    }

    private func linkID(central: CBCentral) -> String {
        "c:\(central.identifier.uuidString)"
    }

    /// Admits a link the remote side opened; a full table gives up its oldest slot.
    private func admitConnected(_ id: String) {
        if let evicted = peers.admitConnected(id, now: Date()) {
            drop(linkID: evicted)
        }
    }

    private func ensureService() {
        guard started, let peripheral, peripheral.state == .poweredOn else { return }
        guard meshCharacteristic == nil else {
            startAdvertising()
            return
        }
        // Also clears a restored service that does not match, which would hide the new one.
        peripheral.removeAllServices()
        let (gatt, characteristic) = NighthawkMeshGattService.make(service: service, characteristic: characteristicUUID)
        meshCharacteristic = characteristic
        peripheral.add(gatt)
    }

    /// Every discovery dials at once (no coalescing timer), so a newcomer can always
    /// connect immediately and may preempt a stalled pending connect.
    private func connect(_ peripheral: CBPeripheral, advertised: Data?, rssi: Int) {
        let id = linkID(peripheral: peripheral)
        let meshID = advertised.flatMap { $0.count == NighthawkMeshFraming.senderLength ? $0 : nil }
        if peripherals[peripheral.identifier] != nil || peers.contains(id) {
            peers.updateRssi(id, rssi: rssi)
            if let meshID { learnMeshID(meshID, of: peripheral) }
            return
        }
        guard mayDial(peripheral, meshID: meshID) else { return }
        switch peers.admitWithRssi(id, rssi: rssi, now: Date(), canConnectImmediately: true) {
        case .rejected:
            return
        case let .admitted(evicted):
            if let evicted { drop(linkID: evicted) }
        }
        advertisedIDs[peripheral.identifier] = meshID
        peripheral.delegate = self
        peripherals[peripheral.identifier] = peripheral
        central?.connect(peripheral, options: nil)
    }

    private func mayDial(_ peripheral: CBPeripheral, meshID: Data?) -> Bool {
        let now = Date()
        cancelling = cancelling.filter { now.timeIntervalSince($0.value.since) < Self.cancelTimeout }
        guard cancelling[peripheral.identifier] == nil,
              dialBackoff.allows(peripheral.identifier, now: now) else { return false }
        guard let meshID else { return true }
        return !linkedMeshIDs.values.contains(meshID)
    }

    /// The mesh id travels in the scan response, which can arrive after the first report. Without
    /// it nobody starts the handshake, so a link that is already up reports it now.
    private func learnMeshID(_ meshID: Data, of peripheral: CBPeripheral) {
        guard advertisedIDs[peripheral.identifier] != meshID else { return }
        advertisedIDs[peripheral.identifier] = meshID
        if characteristics[peripheral.identifier]?.isNotifying == true {
            onReady?(linkID(peripheral: peripheral), meshID)
        }
        refreshScan()
    }

    private func cancel(_ peripheral: CBPeripheral) {
        // CoreBluetooth refuses this while Bluetooth is off, when the connection is gone anyway, and
        // while it still starts. A restored connection stays open then.
        guard let central, central.state == .poweredOn else {
            if central?.state == .unknown { cancelWhenOn.append(peripheral) }
            return
        }
        cancelling[peripheral.identifier] = (peripheral, Date())
        central.cancelPeripheralConnection(peripheral)
    }

    private func drop(linkID: String) {
        peers.forget(linkID)
        pending.removeValue(forKey: linkID)
        linkedMeshIDs.removeValue(forKey: linkID)
        guard let uuid = Self.uuid(linkID) else { return }
        if linkID.hasPrefix("p:") {
            characteristics.removeValue(forKey: uuid)
            advertisedIDs.removeValue(forKey: uuid)
            setupAttempts.removeValue(forKey: uuid)
            if let peripheral = peripherals.removeValue(forKey: uuid), peripheral.state != .disconnected {
                cancel(peripheral)
            }
        } else {
            subscribed.removeValue(forKey: uuid)
            notifying.remove(uuid)
        }
        onDown?(linkID)
        linksChanged()
    }

    /// The link failed before it was usable: also wait before dialling this phone again.
    private func fail(_ peripheral: CBPeripheral) {
        dialBackoff.failed(peripheral.identifier, now: Date())
        drop(linkID: linkID(peripheral: peripheral))
    }

    private func isCurrent(_ peripheral: CBPeripheral) -> Bool {
        peripherals[peripheral.identifier] === peripheral
    }

    /// Looks for the mesh service on a connected peripheral, for a limited time.
    private func setUp(_ peripheral: CBPeripheral) {
        let uuid = peripheral.identifier
        setupCounter += 1
        let attempt = setupCounter
        setupAttempts[uuid] = attempt
        peripheral.discoverServices([service])
        queue.asyncAfter(deadline: .now() + Self.setupTimeout) { [weak self] in
            guard let self, self.setupAttempts[uuid] == attempt, self.isCurrent(peripheral) else { return }
            self.fail(peripheral)
        }
    }

    private func drain(_ linkID: String) {
        guard var queue = pending[linkID], !queue.isEmpty, let uuid = Self.uuid(linkID) else { return }
        if linkID.hasPrefix("p:") {
            guard let peripheral = peripherals[uuid], let characteristic = characteristics[uuid] else { return }
            // Send as many ATT chunks as the peripheral will accept this turn.
            while let chunk = queue.first, peripheral.canSendWriteWithoutResponse {
                peripheral.writeValue(chunk, for: characteristic, type: .withoutResponse)
                queue.removeFirst()
            }
        } else {
            guard let central = subscribed[uuid], let characteristic = meshCharacteristic else { return }
            while let chunk = queue.first,
                  peripheral?.updateValue(chunk, for: characteristic, onSubscribedCentrals: [central]) == true {
                queue.removeFirst()
            }
        }
        pending[linkID] = queue
    }
}

// MARK: - Scanning and advertising
private extension NighthawkBLELink {
    /// A first or last link changes how often to scan.
    func linksChanged() {
        guard started else { return }
        if NighthawkMeshScanPolicy.duty(foreground: foreground, hasLinks: hasLinks) == currentDuty {
            refreshScan()
        } else {
            applyDuty()
        }
    }

    func cancelDuty() {
        dutyTimer?.cancel()
        dutyTimer = nil
        dutyGeneration += 1
        currentDuty = nil
    }

    func applyDuty() {
        guard started, central?.state == .poweredOn else { return }
        cancelDuty()
        let duty = NighthawkMeshScanPolicy.duty(foreground: foreground, hasLinks: hasLinks)
        currentDuty = duty
        startScan()
        startAdvertising()
        guard !duty.isContinuous else { return }
        let generation = dutyGeneration
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + duty.onWindow, repeating: .never)
        timer.setEventHandler { [weak self] in
            guard let self, self.started, self.dutyGeneration == generation else { return }
            self.stopScan()
            self.queue.asyncAfter(deadline: .now() + duty.offWindow) {
                guard self.dutyGeneration == generation else { return }
                self.applyDuty()
            }
        }
        timer.resume()
        dutyTimer = timer
    }

    func startScan() {
        guard started, let central, central.state == .poweredOn else { return }
        let duplicates = NighthawkMeshScanPolicy.allowDuplicates(
            foreground: foreground,
            hasLinks: hasLinks,
            awaitingMeshID: characteristics.keys.contains { advertisedIDs[$0] == nil && linkedMeshIDs["p:\($0.uuidString)"] == nil }
        )
        if central.isScanning && scanAllowsDuplicates == duplicates { return }
        central.scanForPeripherals(
            withServices: [service],
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: duplicates]
        )
        scanAllowsDuplicates = duplicates
    }

    /// Applies changed options to a running scan. A paused one takes them when it resumes.
    func refreshScan() {
        if central?.state == .poweredOn, central?.isScanning == true { startScan() }
    }

    func stopScan() {
        if let central, central.state == .poweredOn { central.stopScan() }
        scanAllowsDuplicates = nil
    }

    func startAdvertising() {
        guard started, meshCharacteristic != nil,
              let peripheral, peripheral.state == .poweredOn, !peripheral.isAdvertising else { return }
        peripheral.startAdvertising([CBAdvertisementDataServiceUUIDsKey: [service]])
    }
}

extension NighthawkBLELink: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            let givenUp = cancelWhenOn
            cancelWhenOn.removeAll()
            givenUp.forEach(cancel)
            resumeRestoredLinks()
            applyDuty()
        } else {
            cancelDuty()
            scanAllowsDuplicates = nil
            cancelling.removeAll()
            for uuid in Array(peripherals.keys) {
                drop(linkID: "p:\(uuid.uuidString)")
            }
        }
    }

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        let restored = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
        for peripheral in restored {
            peripheral.delegate = self
            peripherals[peripheral.identifier] = peripheral
            admitConnected(linkID(peripheral: peripheral))
        }
    }

    /// A restored connection has no characteristic in this process, so it is set up again.
    /// One that ended meanwhile is dropped, or it would keep us from dialling that phone.
    private func resumeRestoredLinks() {
        for (uuid, peripheral) in peripherals where characteristics[uuid] == nil && setupAttempts[uuid] == nil {
            switch peripheral.state {
            case .connected:
                setUp(peripheral)
            case .connecting:
                break
            default:
                drop(linkID: linkID(peripheral: peripheral))
            }
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi: NSNumber
    ) {
        guard started else { return }
        let serviceData = advertisementData[CBAdvertisementDataServiceDataKey] as? [CBUUID: Data]
        let meshID = serviceData?[service]
        connect(peripheral, advertised: meshID, rssi: rssi.intValue)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard isCurrent(peripheral) else {
            // Given up while it was connecting.
            cancel(peripheral)
            return
        }
        peers.markConnected(linkID(peripheral: peripheral))
        setUp(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        if cancelling.removeValue(forKey: peripheral.identifier) != nil { return }
        if isCurrent(peripheral) { fail(peripheral) }
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        if cancelling.removeValue(forKey: peripheral.identifier) != nil { return }
        guard isCurrent(peripheral) else { return }
        if characteristics[peripheral.identifier] == nil {
            fail(peripheral)
        } else {
            drop(linkID: linkID(peripheral: peripheral))
        }
    }
}

extension NighthawkBLELink: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard isCurrent(peripheral) else { return }
        guard error == nil, let gatt = peripheral.services?.first(where: { $0.uuid == service }) else {
            fail(peripheral)
            return
        }
        peripheral.discoverCharacteristics([characteristicUUID], for: gatt)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard isCurrent(peripheral) else { return }
        guard error == nil,
              let characteristic = service.characteristics?.first(where: { $0.uuid == characteristicUUID })
        else {
            fail(peripheral)
            return
        }
        if characteristic.isNotifying {
            // A restored link kept its subscription, and iOS does not report it again.
            becomeReady(peripheral, characteristic)
        } else {
            peripheral.setNotifyValue(true, for: characteristic)
        }
    }

    private func becomeReady(_ peripheral: CBPeripheral, _ characteristic: CBCharacteristic) {
        let uuid = peripheral.identifier
        characteristics[uuid] = characteristic
        setupAttempts.removeValue(forKey: uuid)
        dialBackoff.succeeded(uuid)
        let id = linkID(peripheral: peripheral)
        onReady?(id, advertisedIDs[uuid])
        drain(id)
        linksChanged()
    }

    /// Only now can the phone answer us, so only now is the link ready.
    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard isCurrent(peripheral), characteristic.uuid == characteristicUUID else { return }
        guard error == nil, characteristic.isNotifying else {
            // After didModifyServices this can still be the report about the old service.
            if error != nil { fail(peripheral) }
            return
        }
        becomeReady(peripheral, characteristic)
    }

    /// The phone restarted its mesh while the radio link stayed up. Its new service has no
    /// subscription from us and its session with us is lost, so this is a new link.
    func peripheral(_ peripheral: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        guard isCurrent(peripheral), invalidatedServices.contains(where: { $0.uuid == service }) else { return }
        let uuid = peripheral.identifier
        let id = linkID(peripheral: peripheral)
        characteristics.removeValue(forKey: uuid)
        pending.removeValue(forKey: id)
        linkedMeshIDs.removeValue(forKey: id)
        // The identity may be new too. The next advertisement or frame tells.
        advertisedIDs.removeValue(forKey: uuid)
        onDown?(id)
        setUp(peripheral)
        linksChanged()
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard isCurrent(peripheral), error == nil, let value = characteristic.value else { return }
        onBytes?(linkID(peripheral: peripheral), value)
    }

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        drain(linkID(peripheral: peripheral))
    }
}

extension NighthawkBLELink: CBPeripheralManagerDelegate {
    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        if peripheral.state == .poweredOn {
            for central in meshCharacteristic?.subscribedCentrals ?? [] where subscribed[central.identifier] == nil {
                open(central, notifies: true)
            }
            ensureService()
        } else if peripheral.state != .unknown {
            // iOS forgets the published service and its subscribers with the radio.
            meshCharacteristic = nil
            for uuid in Array(subscribed.keys) {
                drop(linkID: "c:\(uuid.uuidString)")
            }
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, willRestoreState dict: [String: Any]) {
        let services = dict[CBPeripheralManagerRestoredStateServicesKey] as? [CBMutableService] ?? []
        meshCharacteristic = NighthawkMeshGattService.restored(
            from: services,
            service: service,
            characteristic: characteristicUUID
        )
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        if error == nil {
            startAdvertising()
        } else {
            meshCharacteristic = nil
        }
    }

    private func open(_ central: CBCentral, notifies: Bool) {
        let id = linkID(central: central)
        admitConnected(id)
        subscribed[central.identifier] = central
        if notifies { notifying.insert(central.identifier) }
        onReady?(id, nil)
        linksChanged()
    }

    /// iOS tells us when a phone unsubscribes, but not when one leaves that never subscribed. That one
    /// would keep its slot for good, and it cannot receive anything.
    private func expireUnlessSubscribed(_ central: CBCentral) {
        queue.asyncAfter(deadline: .now() + Self.setupTimeout) { [weak self] in
            guard let self, self.subscribed[central.identifier] === central,
                  !self.notifying.contains(central.identifier) else { return }
            self.drop(linkID: self.linkID(central: central))
        }
    }

    func peripheralManager(
        _ peripheral: CBPeripheralManager,
        central: CBCentral,
        didSubscribeTo characteristic: CBCharacteristic
    ) {
        // Subscribing again on the same radio link is what a restarted phone looks like.
        if notifying.contains(central.identifier) {
            drop(linkID: linkID(central: central))
        }
        open(central, notifies: true)
    }

    func peripheralManager(
        _ peripheral: CBPeripheralManager,
        central: CBCentral,
        didUnsubscribeFrom characteristic: CBCharacteristic
    ) {
        drop(linkID: linkID(central: central))
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        guard let first = requests.first else { return }
        var matchedAny = false
        for request in requests {
            guard request.characteristic.uuid == characteristicUUID else { continue }
            matchedAny = true
            if subscribed[request.central.identifier] == nil {
                open(request.central, notifies: false)
                expireUnlessSubscribed(request.central)
            }
            if let value = request.value, !value.isEmpty {
                onBytes?(linkID(central: request.central), value)
            }
        }
        peripheral.respond(to: first, withResult: matchedAny ? .success : .attributeNotFound)
    }

    func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        for central in subscribed.values {
            drain(linkID(central: central))
        }
    }
}
