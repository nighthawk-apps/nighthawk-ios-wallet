import Foundation

/// User-facing copy for native `darkirc_connection_phase` values.
enum DarkircPhaseLabels {
    static func progressMessage(phase: String) -> String {
        switch phase {
        case "connected":
            return "Connected"
        case "starting":
            return "Starting chat…"
        case "waiting_for_peers":
            return "Looking for peers…"
        case "static_sync":
            return "Syncing…"
        case "syncing_dag":
            return "Syncing messages…"
        case "loading_history":
            return "Loading chat history…"
        case "failed":
            return "Chat could not connect. Check your network, then tap Retry."
        case "stopping":
            return "Disconnecting…"
        case "stopped":
            return "Chat is off. Tap Connect to start it."
        default:
            return "Connecting…"
        }
    }

    static func pollStatus(phase: String, elapsedSeconds: Int) -> String {
        let base = progressMessage(phase: phase)
        if elapsedSeconds <= 0 { return base }
        return "\(base) (\(elapsedSeconds)s)"
    }
}