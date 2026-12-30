//
//  Chat+WalletFrames.swift
//  Home
//
//  Reducer handlers for `NHCLUE1:` clue-key sharing and local-only `NHPAY1:` payment notices.
//

import ComposableArchitecture
import Foundation
import Generated
import Models
import SDKSynchronizer
import Utils

extension Chat {
    func walletFramesReducer() -> Reduce<State, Action> {
        Reduce { state, action in
            switch action {
            case let .shareClueKeyConfirmed(contact):
                return handleShareClueKeyConfirmed(contact, state: state)
            case let .paymentRequestDelivered(label, address):
                return .run { [sdkSynchronizer] send in
                    do {
                        _ = try await sdkSynchronizer.shareClueKey(label, address)
                    } catch {
                        await send(.shareClueKeyFinished(error.toDarkFiError().message))
                    }
                }
            case let .queuedPaymentRequestDelivered(channel, text):
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                let uriAddr: String = {
                    guard trimmed.lowercased().hasPrefix("drk:") else { return "" }
                    let body = trimmed.dropFirst(4)
                    return String(body.prefix { $0 != "?" && $0 != "#" })
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                }()
                let addr = uriAddr.isEmpty
                    ? state.receiveAddress.trimmingCharacters(in: .whitespacesAndNewlines)
                    : uriAddr
                guard !addr.isEmpty,
                      let contact = state.dmContacts.first(where: { $0.contactLabel == channel }),
                      contact.supportsWalletFrames
                else { return .none }
                return .run { [label = contact.contactLabel, sdkSynchronizer] send in
                    do {
                        _ = try await sdkSynchronizer.shareClueKey(label, addr)
                    } catch {
                        await send(.shareClueKeyFinished(error.toDarkFiError().message))
                    }
                }
            case let .shareClueKeyFinished(message):
                state.walletFrameFeedback = message
                return .none
            case .dismissWalletFrameFeedback:
                state.walletFrameFeedback = nil
                return .none
            case let .sendPaymentNotice(contactLabel, txHash):
                return handleSendPaymentNotice(contactLabel: contactLabel, txHash: txHash, state: state)
            case let .paymentNoticeSendFailed(message):
                state.walletFrameFeedback = message
                return .none
            case let .resolvePaymentNotice(messageId, rawFrame):
                return resolvePaymentNoticeEffect(messageId: messageId, rawFrame: rawFrame)
            case let .paymentNoticeResolved(messageId, resolved):
                state.paymentNotices[messageId] = resolved
                return .none
            case let .refreshPaymentNotices(includeTerminal):
                return handleRefreshPaymentNotices(includeTerminal: includeTerminal, state: state)
            case .rescanForMissedNoticeTapped:
                return .send(.delegate(.rescanForMissedNotice))
            default:
                return .none
            }
        }
    }

    func resolvePaymentNoticesInThread(
        _ messages: [State.Message],
        existing: [String: State.ResolvedPaymentNotice]
    ) -> Effect<Action> {
        let pending = messages.filter {
            ChatWalletFrames.isPaymentNoticeFrame($0.content) && existing[$0.id] == nil
        }
        guard !pending.isEmpty else { return .none }
        return .run { [sdkSynchronizer] send in
            for message in pending {
                let resolved: State.ResolvedPaymentNotice
                do {
                    resolved = .loaded(try await sdkSynchronizer.paymentNotice(message.content))
                } catch {
                    resolved = .unreadable
                }
                await send(.paymentNoticeResolved(messageId: message.id, resolved))
            }
        }
    }

    private func handleShareClueKeyConfirmed(_ contact: DmContact, state: State) -> Effect<Action> {
        guard contact.supportsWalletFrames else { return .none }
        let knownAddress = state.receiveAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = contact.contactLabel
        return .run { [sdkSynchronizer] send in
            let resolvedAddress: String
            if !knownAddress.isEmpty {
                resolvedAddress = knownAddress
            } else if let fetched = try? await sdkSynchronizer.getAddress()?.stringEncoded.trimmingCharacters(in: .whitespacesAndNewlines),
                      !fetched.isEmpty {
                resolvedAddress = fetched
            } else {
                await send(.shareClueKeyFinished(L10n.Nighthawk.Chat.Errors.walletAddressNotReady))
                return
            }
            do {
                let queued = try await sdkSynchronizer.shareClueKey(label, resolvedAddress)
                let feedback = queued
                    ? L10n.Nighthawk.Chat.shareClueKeyQueued
                    : L10n.Nighthawk.Chat.shareClueKeyAlreadyShared
                await send(.shareClueKeyFinished(feedback))
            } catch {
                await send(.shareClueKeyFinished(error.toDarkFiError().message))
            }
        }
    }

    private func handleSendPaymentNotice(contactLabel: String, txHash: String, state: State) -> Effect<Action> {
        guard let contact = state.dmContacts.first(where: {
            $0.contactLabel.caseInsensitiveCompare(contactLabel) == .orderedSame
        }), contact.supportsWalletFrames else {
            return .none
        }
        let label = contact.contactLabel
        return .run { [sdkSynchronizer] send in
            do {
                try await sdkSynchronizer.sendPaymentNotice(label, txHash)
            } catch {
                await send(.paymentNoticeSendFailed(error.toDarkFiError().message))
            }
        }
    }

    private func resolvePaymentNoticeEffect(messageId: String, rawFrame: String) -> Effect<Action> {
        .run { [sdkSynchronizer] send in
            let resolved: State.ResolvedPaymentNotice
            do {
                resolved = .loaded(try await sdkSynchronizer.paymentNotice(rawFrame))
            } catch {
                resolved = .unreadable
            }
            await send(.paymentNoticeResolved(messageId: messageId, resolved))
        }
    }

    private func handleRefreshPaymentNotices(includeTerminal: Bool, state: State) -> Effect<Action> {
        let targets = state.paymentNoticeMessagesToRefresh(includeTerminal: includeTerminal)
        guard !targets.isEmpty else { return .none }
        return .run { [sdkSynchronizer] send in
            for target in targets {
                let resolved: State.ResolvedPaymentNotice
                do {
                    resolved = .loaded(try await sdkSynchronizer.paymentNotice(target.content))
                } catch {
                    resolved = .unreadable
                }
                await send(.paymentNoticeResolved(messageId: target.id, resolved))
            }
        }
    }
}
