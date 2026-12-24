//
//  ChatReadMark.swift
//  Home
//
//  How far the user has read each thread, and where the "New messages" line goes.
//

import ComposableArchitecture
import Foundation
import Models

extension Chat.State {
    /// The newest message of a thread that was on screen. It only moves forward.
    public struct ReadMark: Codable, Equatable, Sendable {
        public let id: String
        public let timestamp: Date
    }

    /// One look at a thread. `mark` and `openedAt` do not change while it lasts, so the line stays.
    public struct Visit: Equatable, Sendable {
        public let thread: String
        public let mark: ReadMark?
        public let openedAt: Date
        /// The same thread is showing again, for example after the app was in the background.
        public let isReturn: Bool
    }

    var threadKey: String? {
        switch selectedTab {
        case .channels: selectedChannel.map { Self.channelKey($0.id) }
        case .direct: selectedDmContact.map { Self.dmKey($0.id) }
        }
    }

    static func channelKey(_ id: String) -> String { "ch:\(id)" }
    static func dmKey(_ id: String) -> String { "dm:\(id)" }

    /// The message that has the line above it.
    var firstNewMessageId: String? {
        visit.flatMap { ChatReadRule.firstNewMessageId(in: messages, mark: $0.mark, openedAt: $0.openedAt) }
    }
}

enum ChatReadRule {
    typealias Messages = IdentifiedArrayOf<Chat.State.Message>

    /// The first message from someone else that came after `mark` and was sent before `openedAt`.
    /// Without the marked message (trimmed, or replaced by its echo) the time decides.
    static func firstNewMessageId(in messages: Messages, mark: Chat.State.ReadMark?, openedAt: Date) -> String? {
        guard let mark else { return nil }
        let markedIndex = messages.index(id: mark.id)
        let candidates = markedIndex.map { messages[($0 + 1)...] } ?? messages[...]
        return candidates.first {
            !$0.isOutgoing && $0.timestamp < openedAt && (markedIndex != nil || $0.timestamp > mark.timestamp)
        }?.id
    }

    /// The mark after message `id` was seen, or nil when that is not further than `mark`.
    /// A sender's clock can be fast, so the time is never later than `now`.
    static func advanced(
        _ mark: Chat.State.ReadMark?,
        to id: String,
        in messages: Messages,
        now: Date
    ) -> Chat.State.ReadMark? {
        guard let index = messages.index(id: id) else { return nil }
        let timestamp = min(messages[index].timestamp, now)
        guard let mark else { return Chat.State.ReadMark(id: id, timestamp: timestamp) }
        if let markedIndex = messages.index(id: mark.id) {
            guard index > markedIndex else { return nil }
        } else {
            guard timestamp > mark.timestamp else { return nil }
        }
        return Chat.State.ReadMark(id: id, timestamp: max(timestamp, mark.timestamp))
    }

    enum Scroll: Equatable {
        case stay
        /// The line, or the newest message without one.
        case openingPosition
        case bottom
    }

    /// Where the list goes when `added` arrive. `isHeld` is true until the user scrolls by hand
    /// or the view follows a live message to the bottom.
    static func scroll(
        for added: [Chat.State.Message],
        visit: Chat.State.Visit,
        hasLine: Bool,
        isHeld: Bool,
        isNearBottom: Bool
    ) -> Scroll {
        let isOwnSend = added.contains { $0.isOutgoing && ($0.id.hasPrefix("local-") || $0.id.hasPrefix("queued-")) }
        if isOwnSend { return .bottom }
        if isHeld {
            if hasLine, added.contains(where: { $0.timestamp < visit.openedAt }) { return .openingPosition }
            if !hasLine, !visit.isReturn { return .openingPosition }
        }
        return isNearBottom ? .bottom : .stay
    }
}

extension Chat {
    /// Runs after the other reducers, so it sees every way a thread can open or close.
    func readMarkReducer() -> Reduce<State, Action> {
        Reduce { state, action in
            let wasShown = state.isThreadShown
            var effect: Effect<Action> = .none
            switch action {
            case let .threadShown(isShown):
                restoreChatHistoryIfEmpty(&state)
                state.isThreadShown = isShown
            case let .messageSeen(id):
                effect = handleMessageSeen(id, state: &state)
            case .saveReadMarks:
                saveReadMarks(&state)
            default:
                break
            }

            let thread = state.threadKey
            let isSameThread = thread == state.visit?.thread
            guard !isSameThread || state.isThreadShown != wasShown else { return effect }
            if let thread, state.isThreadShown {
                state.visit = State.Visit(
                    thread: thread,
                    mark: state.readMarks[thread],
                    openedAt: date.now,
                    isReturn: isSameThread
                )
            } else if !isSameThread {
                state.visit = nil
            }
            saveReadMarks(&state)
            return .merge(effect, .cancel(id: CancelID.readMarks))
        }
    }

    private func handleMessageSeen(_ id: String, state: inout State) -> Effect<Action> {
        guard state.isThreadShown, let thread = state.visit?.thread, thread == state.threadKey,
              let mark = ChatReadRule.advanced(state.readMarks[thread], to: id, in: state.messages, now: date.now) else {
            return .none
        }
        state.readMarks[thread] = mark
        state.hasUnsavedReadMarks = true
        return .run { send in
            try await clock.sleep(for: .seconds(2))
            await send(.saveReadMarks)
        }
        .cancellable(id: CancelID.readMarks, cancelInFlight: true)
    }

    private func saveReadMarks(_ state: inout State) {
        guard state.hasUnsavedReadMarks else { return }
        state.hasUnsavedReadMarks = false
        ChatHistoryStore.save(channels: state.channelMessages, dms: state.dmMessages, readMarks: state.readMarks)
    }
}
