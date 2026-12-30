//
//  Chat.swift
//  stealth
//
//  DarkFi IRC chat reducer — connects to embedded darkirc via UniFFI event bridge.
//

import ComposableArchitecture
import DarkfiCore
import Foundation
import Generated
import Models
import SubsonicClient
import SwiftUI
import UIKit
import UserPreferencesStorage
import Utils
import WalletStorage

/// Insertion-ordered string set with O(1) lookup and FIFO eviction.
public struct FifoIdSet: Equatable, Sendable, ExpressibleByArrayLiteral {
    private var members: Set<String> = []
    private var order: [String] = []

    public init() {}

    public init(arrayLiteral elements: String...) {
        for element in elements {
            insert(element)
        }
    }

    public var count: Int { members.count }
    public var isEmpty: Bool { members.isEmpty }

    public func contains(_ id: String) -> Bool {
        members.contains(id)
    }

    @discardableResult
    public mutating func insert(_ id: String) -> Bool {
        guard members.insert(id).inserted else { return false }
        order.append(id)
        return true
    }

    public mutating func insert(_ id: String, maxCount: Int) {
        insert(id)
        evictOldest(to: maxCount)
    }

    public mutating func formUnion<S: Sequence>(_ sequence: S) where S.Element == String {
        for item in sequence {
            insert(item)
        }
    }

    @discardableResult
    public mutating func remove(_ id: String) -> String? {
        guard let removed = members.remove(id) else { return nil }
        if let idx = order.firstIndex(of: id) {
            order.remove(at: idx)
        }
        return removed
    }

    public mutating func evictOldest(to maxCount: Int) {
        guard maxCount >= 0, order.count > maxCount else { return }
        let dropCount = order.count - maxCount
        for id in order.prefix(dropCount) {
            members.remove(id)
        }
        order.removeFirst(dropCount)
    }
}

extension Chat {
    @ObservableState
    public struct State: Equatable {
        /// Connection state for the embedded chat daemon.
        public enum ConnectionState: Equatable {
            case disconnected
            case connecting
            case startingDaemon
            case waitingForDagSync
            case connectedDirect
            case connectedViaTor
            case connectedViaNym
            case degraded
            case error

            public var isConnected: Bool {
                switch self {
                case .connectedDirect, .connectedViaTor, .connectedViaNym:
                    return true
                default:
                    return false
                }
            }

            public var label: String {
                switch self {
                case .disconnected: return L10n.Nighthawk.Chat.routeOffline
                case .connecting: return L10n.Nighthawk.Chat.Status.connecting
                case .startingDaemon: return L10n.Nighthawk.Chat.Status.starting
                case .waitingForDagSync: return L10n.Nighthawk.Chat.Status.syncingMessages
                case .connectedDirect: return L10n.Nighthawk.Chat.Status.connectedDirect
                case .connectedViaTor: return L10n.Nighthawk.Chat.Status.connectedTor
                case .connectedViaNym: return L10n.Nighthawk.Chat.Status.connectedNym
                case .degraded: return L10n.Nighthawk.Chat.routeDegraded
                case .error: return L10n.Nighthawk.Chat.Status.notConnected
                }
            }

            public var indicatorColor: String {
                switch self {
                case .connectedDirect, .connectedViaTor, .connectedViaNym: return "green"
                case .connecting, .startingDaemon, .waitingForDagSync, .degraded: return "yellow"
                case .disconnected, .error: return "red"
                }
            }
        }

        /// Status of the embedded DarkIRC node.
        public enum EmbeddedNodeStatus: Equatable {
            case notUsed
            case starting
            case waitingForPeers
            case syncingDag
            case ready
            case failed

            public var label: String {
                switch self {
                case .notUsed: return L10n.Nighthawk.Chat.routeOffline
                case .starting: return L10n.Nighthawk.Chat.Status.starting
                case .waitingForPeers: return L10n.Nighthawk.Chat.Status.lookingForPeers
                case .syncingDag: return L10n.Nighthawk.Chat.Status.syncingMessages
                case .ready: return L10n.Nighthawk.Chat.Status.ready
                case .failed: return L10n.Nighthawk.Chat.Status.failedShort
                }
            }
        }

        public struct Message: Equatable, Identifiable {
            public let id: String
            public let sender: String
            public let content: String
            public let channel: String
            public let timestamp: Date
            public let isOutgoing: Bool
            public let failedToDecrypt: Bool

            public init(
                id: String = UUID().uuidString,
                sender: String,
                content: String,
                channel: String = "",
                timestamp: Date = Date(),
                isOutgoing: Bool = false,
                failedToDecrypt: Bool = false
            ) {
                self.id = id
                self.sender = sender
                self.content = content
                self.channel = channel
                self.timestamp = timestamp
                self.isOutgoing = isOutgoing
                self.failedToDecrypt = failedToDecrypt
            }
        }

        public struct Channel: Equatable, Identifiable, Hashable {
            public let id: String
            public let name: String
            public let topic: String
            public var unreadCount: Int

            public init(
                id: String? = nil,
                name: String,
                topic: String = "",
                unreadCount: Int = 0
            ) {
                self.id = id ?? name
                self.name = name
                self.topic = topic
                self.unreadCount = unreadCount
            }

            public func hash(into hasher: inout Hasher) {
                hasher.combine(id)
            }
        }

        public enum ChatTab: String, Equatable, CaseIterable {
            case channels = "Channels"
            case direct = "Direct"
        }

        public var channels: IdentifiedArrayOf<Channel> = []
        public var selectedChannel: Channel?
        public var messages: IdentifiedArrayOf<Message> = []
        public var channelMessages: [String: [Message]] = [:]
        public var composedMessage: String = ""
        public var composerDrafts: [String: String] = [:]

        public var composerKey: String {
            selectedTab == .direct
                ? "dm:\(selectedDmContact?.id ?? "")"
                : "ch:\(selectedChannel?.id ?? "")"
        }

        mutating func moveComposer(from previous: String) {
            let next = composerKey
            guard previous != next else { return }
            if composedMessage.isEmpty {
                composerDrafts.removeValue(forKey: previous)
            } else {
                composerDrafts[previous] = composedMessage
            }
            composedMessage = composerDrafts[next] ?? ""
        }

        public var connectionState: ConnectionState = .disconnected
        public var fudNotice: String?
        public var embeddedNodeStatus: EmbeddedNodeStatus = .notUsed
        public var diagnosticDetail: String?
        public var nickname: String = DarkfiChatDefaults.persistentNickname()
        public var receiveAddress: String = ""
        public var chainTip: Int = 0
        public var lightStatusMessage: String?
        public var privacyNetwork: NighthawkSetting.PrivacyNetwork = .default
        /// The user switched the chat node off in the chat settings.
        public var isNodeOff = false
        public var dagSyncCount: Int = 0
        public var dagSyncProgress: String?
        public static let maxSeenEventIds = 10_000
        public static let maxTerminatedCallIds = 256

        /// Ready BLE mesh links (0 when mesh is off). Feeds the flow-sync wave like Android.
        public var meshPeerCount: Int = 0
        public var seenEventIds: FifoIdSet = []
        /// Delivery ids contacts acknowledged; outgoing `nhmsg:<id>` bubbles show "delivered".
        public var deliveredMessageIds: Set<String> = ChatDeliveryStore.load()

        public var selectedTab: ChatTab = .channels
        public enum ResolvedPaymentNotice: Equatable, Sendable {
            case loaded(DarkfiPaymentNotice)
            case unreadable
        }

        public var dmContacts: [DmContact] = []
        public var dmConversations: [DmConversation] = []
        public var selectedDmContact: DmContact?
        public var dmMessages: [String: [Message]] = [:]
        /// Resolved `NHPAY1:` cards keyed by message ID.
        public var paymentNotices: [String: ResolvedPaymentNotice] = [:]
        public var walletFrameFeedback: String?
        /// By `threadKey`.
        public var readMarks: [String: ReadMark] = [:]
        var hasUnsavedReadMarks = false
        /// The chat page is on screen and the app is in the foreground.
        var isThreadShown = false
        var visit: Visit?
        @Presents public var newDmConversation: NewDmConversation.State?
        public var showSharePubkeyWarning: Bool = false
        public var myDmPublicKey: String?
        public var myNhid: String?
        public enum CallPhase: String, Equatable, Sendable {
            case outgoing
            case incoming
            case active
            case ended
        }
        public var callPhase: CallPhase?
        public var callPeer: String?
        public var callId: String = ""
        public var callVideo: Bool = false
        public var callPeerRinging: Bool = false
        public var callMuted: Bool = false
        public var callVideoEnabled: Bool = false
        public var callSasCode: String?
        public var callIcePolicySummary: String = NhCallIceConfig.relayMissingSummary
        /// `peer|call id` of calls that are over, so that a frame delivered again does not ring.
        public var terminatedCallIds: FifoIdSet = []
        /// Remote ICE candidates that arrived before their offer (DAG order is not send order).
        public var earlyCallCandidates = EarlyCallCandidateBuffer()
        /// Reflects live `BlackhawkRtc.CallEngine` DTLS-SRTP media link state.
        public var callMediaLinked: Bool = false
        public var callPeerMuted: Bool = false
        public var callPeerCameraOn: Bool = false
        /// An offer the call engine still checks. It rings once the engine takes it.
        public var incomingOffer: IncomingOffer?
        /// Answer was tapped in a notification before the offer was here (cold launch / resume).
        /// Applied when that peer's offer arrives, if still fresh.
        public var pendingNotificationAnswer: PendingAnswer?

        public struct PendingAnswer: Equatable, Sendable {
            /// Nil when the notification did not name the caller.
            public let peer: String?
            public let since: Date

            public init(peer: String?, since: Date) {
                self.peer = peer
                self.since = since
            }

            func isFor(_ caller: String?) -> Bool {
                guard let peer else { return true }
                return caller?.caseInsensitiveCompare(peer) == .orderedSame
            }
        }

        public struct IncomingOffer: Equatable, Sendable {
            public let peer: String
            public let contactId: String
            public let callId: String
            public let video: Bool
            public let icePolicySummary: String
        }

        public struct PendingCallSignal: Equatable, Sendable {
            public let peer: String
            public let wire: String
            public let callId: String
            public let isTerminal: Bool
        }
        public var pendingCallSignals: [PendingCallSignal] = []

        public func paymentNoticeMessagesToRefresh(includeTerminal: Bool) -> [(id: String, content: String)] {
            var result: [(id: String, content: String)] = []
            for messages in dmMessages.values {
                for message in messages where ChatWalletFrames.isPaymentNoticeFrame(message.content) {
                    let needsRefresh: Bool
                    if includeTerminal {
                        needsRefresh = true
                    } else {
                        switch paymentNotices[message.id] {
                        case .none:
                            needsRefresh = true
                        case let .loaded(notice):
                            needsRefresh = notice.status == .sent
                                || notice.status == .pending
                                || notice.status == .maybeMissed
                        case .unreadable:
                            needsRefresh = true
                        }
                    }
                    if needsRefresh {
                        result.append((id: message.id, content: message.content))
                    }
                }
            }
            return result
        }

        public init() {
            let defaults = DarkfiChatDefaults.defaultPublicChannels.map { name in
                Channel(
                    name: name,
                    topic: DarkfiChatDefaults.defaultChannelTopics[name] ?? ""
                )
            }
            self.channels = IdentifiedArrayOf(uniqueElements: defaults)
            self.selectedChannel = defaults.first
        }
    }
}
