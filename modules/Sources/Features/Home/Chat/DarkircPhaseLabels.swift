import Foundation

/// User-facing copy for native `darkirc_connection_phase` values.
enum DarkircPhaseLabels {
    static func progressMessage(phase: String) -> String {
        switch phase {
        case "connected":
            return "Connected"
        case "starting":
            return "Starting DarkIRC…"
        case "waiting_for_peers":
            return "Waiting for peers…"
        case "static_sync":
            return "Syncing network graph…"
        case "syncing_dag":
            return "Syncing messages…"
        case "loading_history":
            return "Loading chat history…"
        case "failed":
            return "DarkIRC could not connect"
        case "stopping":
            return "Stopping DarkIRC…"
        case "stopped":
            return "DarkIRC stopped"
        default:
            return "Connecting to DarkIRC…"
        }
    }

    static func pollStatus(phase: String, elapsedSeconds: Int) -> String {
        let base = progressMessage(phase: phase)
        if elapsedSeconds <= 0 { return base }
        return "\(base) (\(elapsedSeconds)s)"
    }
}