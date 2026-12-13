import Foundation
import Generated

/// User-facing copy for native `darkirc_connection_phase` values.
enum DarkircPhaseLabels {
    static func progressMessage(phase: String) -> String {
        switch phase {
        case "connected":
            return L10n.Nighthawk.Chat.Status.connected
        case "starting":
            return L10n.Nighthawk.Chat.Status.starting
        case "waiting_for_peers":
            return L10n.Nighthawk.Chat.Status.lookingForPeers
        case "static_sync":
            return L10n.Nighthawk.Chat.Status.syncing
        case "syncing_dag":
            return L10n.Nighthawk.Chat.Status.syncingMessages
        case "loading_history":
            return L10n.Nighthawk.Chat.Status.loadingHistory
        case "failed":
            return L10n.Nighthawk.Chat.Status.failed
        case "stopping":
            return L10n.Nighthawk.Chat.Status.disconnecting
        case "stopped":
            return L10n.Nighthawk.Chat.Status.off
        default:
            return L10n.Nighthawk.Chat.Status.connecting
        }
    }

    static func pollStatus(phase: String, elapsedSeconds: Int) -> String {
        let base = progressMessage(phase: phase)
        if elapsedSeconds <= 0 { return base }
        return L10n.Nighthawk.Chat.Status.withSeconds(base, elapsedSeconds)
    }
}
