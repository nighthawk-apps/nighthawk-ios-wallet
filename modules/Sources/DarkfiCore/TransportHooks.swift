import Foundation
import Network
import os

private enum TransportApplyABI {
    @_silgen_name("nh_transport_apply")
    static func apply(_ kind: Int32, _ nymPort: Int32, _ torPort: Int32) -> Int32
}

/// Tells a move to another network from the many path updates that are none.
///
/// iOS reports the path at launch and again whenever a detail of it changes. Each report used to drop
/// the Nym tunnel, which takes about ten seconds to replace and cuts chat off meanwhile.
struct NetworkMoves {
    private var interface: String?
    private var wasOffline = false

    /// `interface` is the preferred one, such as `en0` for Wi-Fi.
    mutating func isMove(online: Bool, interface: String) -> Bool {
        guard online else {
            wasOffline = true
            return false
        }
        defer {
            self.interface = interface
            wasOffline = false
        }
        guard let previous = self.interface else { return false }
        return wasOffline || previous != interface
    }
}

/// Direct UniFFI + C ABI transport lifecycle hooks (no runtime `dlsym` lookup).
public enum TransportHooks {
    private static let lock = NSLock()
    private static var didInstall = false
    private static let pathMonitor = NWPathMonitor()
    private static let moves = OSAllocatedUnfairLock(initialState: NetworkMoves())

    public static func install() {
        lock.lock()
        let start = !didInstall
        didInstall = true
        lock.unlock()
        guard start else { return }
        pathMonitor.pathUpdateHandler = { path in
            let online = path.status == .satisfied
            let interface = path.availableInterfaces.first?.name ?? ""
            if moves.withLock({ $0.isMove(online: online, interface: interface) }) {
                transportOnNetworkChanged()
            }
        }
        pathMonitor.start(queue: DispatchQueue(label: "nh.transport.path"))
    }

    public static func onBackground() {
        transportOnBackground()
    }

    public static func onForeground() {
        transportOnForeground()
    }

    public static func setMesh(_ isEnabled: Bool) {
        transportSetMeshEnabled(on: isEnabled)
    }

    public static func continueWithoutNym() {
        transportContinueWithoutNym()
    }

    public static func clearSessionOverride() {
        transportClearSessionOverride()
    }

    public static func setDirectDisabled(_ disabled: Bool) {
        transportSetDirectDisabled(disabled: disabled)
    }

    public static func isDirectDisabled() -> Bool {
        transportIsDirectDisabled()
    }

    /// `kind`: 0 Nym, 1 Tor, 2 Direct.
    public static func apply(kind: Int32, nymPort: Int32, torPort: Int32) {
        _ = TransportApplyABI.apply(kind, nymPort, torPort)
    }
}
