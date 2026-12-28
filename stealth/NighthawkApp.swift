import App
import BackgroundTasks
import ComposableArchitecture
import ExportSeed
import Foundation
import Generated
import Home
import SDKSynchronizer
import SwiftUI
import Utils
import WalletStorage

@main
struct NighthawkApp: App {
    @Environment(\.scenePhase) private var scenePhase

    private static let isRunningTests =
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    /// Stored once — constructing Store inside `body` re-creates it on every
    /// scenePhase invalidation and wipes navigation / auth / effects.
    private static let sharedStore = Store(
        initialState: AppReducer.State()
    ) {
        AppReducer()
    }

    var body: some Scene {
        WindowGroup {
            if Self.isRunningTests {
                EmptyView()
            } else {
                AppView(store: Self.sharedStore)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onChange(of: scenePhase) { _, newPhase in
                    switch newPhase {
                    case .active:
                        // End DarkIRC background task; Chat reducer's scenePhaseChanged
                        // reconnects with a fresh event callback if the daemon died.
                        DarkircDaemonManager.shared.handleForegrounding()

                    case .background:
                        // Don't stop darkirc — request a short background execution
                        // window so P2P/DAG can survive the OS grace period.
                        DarkircDaemonManager.shared.handleBackgrounding()

                        // Schedule background sync task
                        let request = BGAppRefreshTaskRequest(identifier: "com.nighthawkapps.sync")
                        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60) // 15 minutes
                        do {
                            try BGTaskScheduler.shared.submit(request)
                        } catch {
                            LoggerProxy.warn("Failed to schedule background task: \(error.localizedDescription)")
                        }

                    default:
                        break
                    }
                }
            }
        }
        // Initial iPad window is large enough for the rail. The user can still
        // shrink it; under 600pt the bottom tabs return.
        .defaultSize(width: 1024, height: 1366)
        .backgroundTask(.appRefresh("com.nighthawkapps.sync")) {
            _ = try? await SDKSynchronizerClient.liveValue.refreshNow()
        }
    }

    init() {
        FontFamily.registerAllCustomFonts()
        guard !Self.isRunningTests else { return }
        WalletNetworkWarmStart.startIfNeeded()
        ChatNotificationRouter.install()
        // Up to 3.3.04 the receipts of chat payments were kept here, unencrypted.
        UserDefaults.standard.removeObject(forKey: "nighthawk.chatReceipts.v1")
        ExportSeedFile.deleteLeftovers()
    }
}
