//
//  TorNetworkTests.swift
//  stealthTests
//
//  Tests for TorNetwork reducer — the app network, Tor options, Nym status and Done.
//

import ComposableArchitecture
import MnemonicClient
import Models
import SDKSynchronizer
import UserPreferencesStorage
import WalletStorage
import XCTest
@testable import Home

@MainActor
final class TorNetworkTests: XCTestCase {
    private let steps = RouteSteps()

    func testInitialState() {
        let state = TorNetwork.State()
        XCTAssertEqual(state.privacyNetwork, .nym)
        XCTAssertTrue(state.isNymEnabled)
        XCTAssertEqual(state.nymStatus, .stopped)
        XCTAssertEqual(state.torMode, .embeddedArti)
        XCTAssertEqual(state.externalSocksAddress, "127.0.0.1")
        XCTAssertEqual(state.externalSocksPort, "9050")
        XCTAssertFalse(state.isTorEnabled)
        XCTAssertTrue(state.isUsingEmbedded)
    }

    func testSocksDescription_EmbeddedEnabled() {
        XCTAssertTrue(torState().socksDescription.contains("Loopback"))
    }

    func testSocksDescription_External() {
        XCTAssertTrue(torState(mode: .externalSocks).socksDescription.contains("external"))
    }

    func testPrivacyNetworkSelected_SameNetworkIsNoOp() async throws {
        let store = makeStore(TorNetwork.State())
        await store.send(.privacyNetworkSelected(.nym))
    }

    func testLateNymStatusIsIgnoredOnAnotherNetwork() async throws {
        let store = makeStore(torState())
        await store.send(.nymStatusChanged(.failed))
    }

    func testNymStatusChanged() async throws {
        let store = makeStore(TorNetwork.State())
        await store.send(.nymStatusChanged(.connected)) { $0.nymStatus = .connected }
    }

    /// The transport starts the built-in Tor each time. It must not take the port of the user's own Tor.
    func testTorWithOwnProxyStopsTheBuiltInOneAgain() async throws {
        var state = TorNetwork.State()
        state.torMode = .externalSocks
        let store = makeStore(state, usesBuiltInTor: false)

        await store.send(.privacyNetworkSelected(.tor)) { $0.privacyNetwork = .tor }
        await store.receive(\.startNym)
        XCTAssertEqual(steps.taken, ["stop Tor", "apply tor 9050", "stop Tor", "restart chat"])
    }

    func testSwitchToOwnProxyMovesChatAndWallet() async throws {
        let store = makeStore(torState(), usesBuiltInTor: false)

        await store.send(.torModeChanged(.externalSocks)) { $0.torMode = .externalSocks }
        await store.receive(\.startNym)
        XCTAssertEqual(steps.taken, ["stop Tor", "apply tor 9050", "stop Tor", "restart chat"])
    }

    func testTorModeWithoutTorChangesOnlyTheSetting() async throws {
        let store = makeStore(TorNetwork.State())
        await store.send(.torModeChanged(.externalSocks)) { $0.torMode = .externalSocks }
        XCTAssertEqual(steps.taken, [])
    }

    /// A Tor that runs already stays on its old port, so it has to stop first.
    func testDoneWithANewPortStopsTorBeforeItStartsAgain() async {
        var state = torState()
        state.externalSocksPort = "9150"
        let store = makeStore(state)

        await store.send(.doneTapped)
        await store.receive(\.startNym)
        await store.receive(.delegate(.dismiss))
        XCTAssertEqual(steps.taken, ["stop Tor", "apply tor 9150", "restart chat"])
    }

    func testDoneWithoutAChangeLeavesTheConnectionsAlone() async {
        let store = makeStore(torState())

        await store.send(.doneTapped)
        await store.receive(.delegate(.dismiss))
        XCTAssertEqual(steps.taken, [])
    }

    private func torState(mode: TorNetwork.State.TorMode = .embeddedArti) -> TorNetwork.State {
        var state = TorNetwork.State()
        state.privacyNetwork = .tor
        state.torMode = mode
        return state
    }

    private func makeStore(_ state: TorNetwork.State, usesBuiltInTor: Bool = true) -> TestStoreOf<TorNetwork> {
        let port = LockIsolated("9050")
        var prefs = UserPreferencesStorageClient.liveValue
        prefs.setWalletPrivacyNetwork = { _ in }
        prefs.useEmbeddedTor = { usesBuiltInTor }
        prefs.setUseEmbeddedTor = { _ in }
        prefs.torSocksHost = { "127.0.0.1" }
        prefs.setTorSocksHost = { _ in }
        prefs.torSocksPort = { port.value }
        prefs.setTorSocksPort = { port.setValue($0) }
        return TestStore(initialState: state, reducer: TorNetwork.init) {
            $0.sdkSynchronizer = .inert
            $0.userStoredPreferences = prefs
            $0.walletStorage = .noOp
            $0.mnemonic = .mock
            $0.networkRouteChange = steps.change
        }
    }
}

final class NetworkRouteChangeTests: XCTestCase {
    private let steps = RouteSteps()

    func testAWrongPortFallsBackToTheUsualOne() {
        XCTAssertEqual(NetworkRoute(network: .tor, torPort: "99999", usesBuiltInTor: true).torPort, 9050)
        XCTAssertEqual(NetworkRoute(network: .tor, torPort: nil, usesBuiltInTor: true).torPort, 9050)
    }

    /// Both choices wait while the first step of an earlier one still runs.
    func testTheLastOfSeveralQuickChoicesWins() async {
        let opened = LockIsolated<[String]>([])
        let gate = DispatchSemaphore(value: 0)
        let isBlocked = LockIsolated(true)
        let entered = expectation(description: "first change runs")
        let change = NetworkRouteChange(steps: .init(
            applyTransport: { [steps] route in
                steps.add("apply \(route.network.rawValue)")
                guard isBlocked.value else { return }
                entered.fulfill()
                gate.wait()
            },
            stopBuiltInTor: {},
            restartChat: { [steps] in steps.add("restart chat") }
        ))
        let reopened = expectation(description: "wallet opened again")
        @Sendable func move(to network: NighthawkSetting.PrivacyNetwork) async {
            await change.move(to: NetworkRoute(network: network, torPort: nil, usesBuiltInTor: true)) {
                opened.withValue { $0.append(network.rawValue) }
                reopened.fulfill()
            }
        }

        let first = Task { await move(to: .direct) }
        await fulfillment(of: [entered], timeout: 5)
        let second = Task { await move(to: .tor) }
        while change.latestNumber < 2 { await Task.yield() }
        let third = Task { await move(to: .nym) }
        while change.latestNumber < 3 { await Task.yield() }
        isBlocked.setValue(false)
        gate.signal()
        for task in [first, second, third] { await task.value }
        await fulfillment(of: [reopened], timeout: 5)

        XCTAssertEqual(steps.taken, ["apply direct", "restart chat", "apply nym", "restart chat"])
        XCTAssertEqual(opened.value, ["nym"])
    }

    func testAClosedPageDoesNotStopTheMove() async {
        let reopened = expectation(description: "wallet opened again")
        let page = Task { [steps] in
            while !Task.isCancelled { await Task.yield() }
            await steps.change.move(to: NetworkRoute(network: .direct, torPort: nil, usesBuiltInTor: true)) {
                if !Task.isCancelled { reopened.fulfill() }
            }
        }
        page.cancel()
        await fulfillment(of: [reopened], timeout: 5)
        XCTAssertEqual(steps.taken, ["apply direct 9050", "restart chat"])
    }
}

/// Writes down what a network change does.
private final class RouteSteps: Sendable {
    private let list = LockIsolated<[String]>([])

    var taken: [String] { list.value }

    func add(_ step: String) {
        list.withValue { $0.append(step) }
    }

    var change: NetworkRouteChange {
        NetworkRouteChange(steps: .init(
            applyTransport: { self.add("apply \($0.network.rawValue) \($0.torPort)") },
            stopBuiltInTor: { self.add("stop Tor") },
            restartChat: { self.add("restart chat") }
        ))
    }
}
