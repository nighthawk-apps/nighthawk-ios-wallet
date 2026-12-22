import Foundation
import Generated
import Models
import SubsonicClient
import UIKit
import UserNotifications
import UserPreferencesStorage

/// Local chat alerts: no self-echo, no DAG replay, lockscreen shows a generic body.
/// Tap stores the thread; Home consumes it and opens that DM or channel.
public enum ChatNotificationRouter {
    public enum PendingCallAction: String, Equatable, Sendable {
        case answer
        case decline
        case open
    }

    private static let pendingKey = "nighthawk.pendingChatThread"
    private static let pendingCardKey = "nighthawk.pendingContactCard"
    private static let pendingCallActionKey = "nighthawk.pendingCallAction"
    private static let pendingCallPeerKey = "nighthawk.pendingCallPeer"
    public static let pendingContactCardNotification = Notification.Name("nighthawk.pendingContactCardAvailable")
    public static let pendingCallActionNotification = Notification.Name("nighthawk.pendingCallActionAvailable")
    public static let callCategoryId = "NH_CALL"
    public static let callAnswerActionId = "NH_CALL_ANSWER"
    public static let callDeclineActionId = "NH_CALL_DECLINE"

    private static let stateLock = NSLock()
    private static var callAlertActiveStorage = false
    private static let delegate = Delegate()

    public static var isCallAlertActive: Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return callAlertActiveStorage
    }

    private static func setCallAlertActive(_ active: Bool) {
        stateLock.lock()
        callAlertActiveStorage = active
        stateLock.unlock()
    }

    /// Answer requires the device to be unlocked, and the app still refuses to pick up
    /// until the wallet PIN is entered (or no PIN is set).
    public static func callAnswerOptions() -> UNNotificationActionOptions {
        [.foreground, .authenticationRequired]
    }

    /// An Answer tap while the wallet is locked opens the app instead of joining the call.
    public static func resolvedPendingCallAction(_ requested: PendingCallAction) -> PendingCallAction {
        if requested == .answer && ChatNotificationPolicy.appLocked() {
            return .open
        }
        return requested
    }

    public static func install() {
        ChatNotificationPolicy.installSessionLock(biometricsEnabled: { UserPreferencesStorage.live.areBiometricsEnabled })
        let center = UNUserNotificationCenter.current()
        center.delegate = delegate
        let answerAction = UNNotificationAction(
            identifier: callAnswerActionId,
            title: L10n.Nighthawk.Calls.answer,
            options: callAnswerOptions()
        )
        let declineAction = UNNotificationAction(
            identifier: callDeclineActionId,
            title: L10n.Nighthawk.Calls.decline,
            options: [.destructive]
        )
        let callCategory = UNNotificationCategory(
            identifier: callCategoryId,
            actions: [answerAction, declineAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        center.setNotificationCategories([callCategory])
    }

    public static func setPendingContactCard(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        UserDefaults.standard.set(trimmed, forKey: pendingCardKey)
        NotificationCenter.default.post(name: pendingContactCardNotification, object: nil)
    }

    public static func takePendingContactCard() -> String? {
        let value = UserDefaults.standard.string(forKey: pendingCardKey)
        UserDefaults.standard.removeObject(forKey: pendingCardKey)
        return value?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }

    public static func takePending() -> String? {
        let value = UserDefaults.standard.string(forKey: pendingKey)
        UserDefaults.standard.removeObject(forKey: pendingKey)
        return value?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
    }

    public static func takePendingCallAction() -> (action: PendingCallAction, peer: String?)? {
        let raw = UserDefaults.standard.string(forKey: pendingCallActionKey)
        let peer = UserDefaults.standard.string(forKey: pendingCallPeerKey)
        UserDefaults.standard.removeObject(forKey: pendingCallActionKey)
        UserDefaults.standard.removeObject(forKey: pendingCallPeerKey)
        guard let raw, let action = PendingCallAction(rawValue: raw) else { return nil }
        return (action, peer?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty)
    }

    private static func recordPendingCallAction(_ action: PendingCallAction, peer: String?) {
        UserDefaults.standard.set(action.rawValue, forKey: pendingCallActionKey)
        if let peer, !peer.isEmpty {
            UserDefaults.standard.set(peer, forKey: pendingCallPeerKey)
        } else {
            UserDefaults.standard.removeObject(forKey: pendingCallPeerKey)
        }
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: pendingCallActionNotification, object: nil)
        }
    }

    /// Drops every pending chat, card, and call handoff. Used when the wallet is deleted.
    public static func clearPendingKeys() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: pendingKey)
        defaults.removeObject(forKey: pendingCardKey)
        defaults.removeObject(forKey: pendingCallActionKey)
        defaults.removeObject(forKey: pendingCallPeerKey)
        setCallAlertActive(false)
        ContactCardHandoff.clear()
    }

    struct NotificationEvent: Sendable {
        let nick: String
        let body: String
        let thread: String
        let isOutgoing: Bool
        let timestamp: Date
        let ownNick: String
    }

    private static func onMain(_ work: @escaping @MainActor () -> Void) {
        if Thread.isMainThread {
            MainActor.assumeIsolated { work() }
        } else {
            DispatchQueue.main.async { work() }
        }
    }

    static func maybeNotify(_ event: NotificationEvent) {
        guard ChatNotificationPolicy.shouldAlert(
            isOutgoing: event.isOutgoing,
            ownNick: event.ownNick,
            nick: event.nick,
            timestamp: event.timestamp
        ) else { return }
        onMain {
            if UIApplication.shared.applicationState == .active {
                if !ChatNotificationPolicy.appLocked() {
                    NighthawkSounds.play(.chat)
                }
                return
            }
            let content = UNMutableNotificationContent()
            content.title = L10n.Nighthawk.Notifications.title
            content.body = ChatNotificationPolicy.lockscreenText
            content.userInfo = ["nighthawk_chat_thread": event.thread]
            if NighthawkSounds.isEnabled {
                content.sound = UNNotificationSound(named: UNNotificationSoundName(NighthawkSound.chat.filename))
            }
            let request = UNNotificationRequest(
                identifier: "chat-\(event.thread)-\(Int(event.timestamp.timeIntervalSince1970))",
                content: content,
                trigger: nil
            )
            UNUserNotificationCenter.current().add(request)
        }
    }

    public static let callAlertId = "nighthawk-incoming-call"

    /// Shown when an incoming call arrives. Cancelled on answer, decline, hangup, and remote end.
    public static func notifyIncomingCall(video: Bool, peer: String? = nil) {
        setCallAlertActive(true)
        let cleanPeer = peer?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        onMain {
            guard isCallAlertActive else { return }
            let content = UNMutableNotificationContent()
            // Lock-screen safe like chat alerts: never show the contact name; peer stays in userInfo.
            content.title = L10n.Nighthawk.Notifications.title
            content.body = video ? L10n.Nighthawk.Calls.incomingVideo : L10n.Nighthawk.Calls.incomingAudio
            content.categoryIdentifier = callCategoryId
            if let cleanPeer {
                content.userInfo = ["nighthawk_call_peer": cleanPeer, "nighthawk_chat_thread": cleanPeer]
            }
            // In foreground, NighthawkSounds.ring loops the Kenney ringer; keep notification silent there.
            let isForeground = UIApplication.shared.applicationState == .active
            if !isForeground, NighthawkSounds.isEnabled {
                content.sound = UNNotificationSound.default
            }
            let request = UNNotificationRequest(identifier: callAlertId, content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request)
        }
    }

    public static func cancelCallAlert() {
        setCallAlertActive(false)
        UserDefaults.standard.removeObject(forKey: pendingCallActionKey)
        UserDefaults.standard.removeObject(forKey: pendingCallPeerKey)
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [callAlertId])
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [callAlertId])
    }

    private final class Delegate: NSObject, UNUserNotificationCenterDelegate {
        func userNotificationCenter(
            _ center: UNUserNotificationCenter,
            willPresent notification: UNNotification
        ) async -> UNNotificationPresentationOptions {
            if notification.request.identifier == ChatNotificationRouter.callAlertId {
                if ChatNotificationPolicy.appLocked() {
                    return []
                }
                return [.banner, .list]
            }
            return []
        }

        func userNotificationCenter(
            _ center: UNUserNotificationCenter,
            didReceive response: UNNotificationResponse
        ) async {
            let userInfo = response.notification.request.content.userInfo
            if response.notification.request.identifier == ChatNotificationRouter.callAlertId
                || response.notification.request.content.categoryIdentifier == ChatNotificationRouter.callCategoryId {
                let peer = userInfo["nighthawk_call_peer"] as? String
                ChatNotificationRouter.setCallAlertActive(false)
                switch response.actionIdentifier {
                case ChatNotificationRouter.callAnswerActionId:
                    let action = ChatNotificationRouter.resolvedPendingCallAction(.answer)
                    ChatNotificationRouter.recordPendingCallAction(action, peer: peer)
                case ChatNotificationRouter.callDeclineActionId:
                    ChatNotificationRouter.recordPendingCallAction(.decline, peer: peer)
                case UNNotificationDismissActionIdentifier:
                    break
                default:
                    ChatNotificationRouter.recordPendingCallAction(.open, peer: peer)
                }
                return
            }
            let thread = userInfo["nighthawk_chat_thread"] as? String
            if let thread, !thread.isEmpty {
                UserDefaults.standard.set(thread, forKey: ChatNotificationRouter.pendingKey)
            }
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// Call and chat secrets removed with the wallet. The reducer and tests share this
/// so a wipe cannot forget the relay list, delivery book, or a live media engine.
public enum ChatSessionWipe {
    public static func eraseCallAndChatSecrets() {
        NhCallIceConfig.wipePersistedCallConfig()
        ChatDeliveryStore.clearAll()
        ChatNotificationRouter.clearPendingKeys()
        ContactCardHandoff.clear()
        WalletSessionAuth.setAuthenticated(false)
        NhRtcMediaController.shared.stop()
    }
}
