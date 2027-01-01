// swiftlint:disable all
// Generated using SwiftGen — https://github.com/SwiftGen/SwiftGen

import Foundation

// swiftlint:disable superfluous_disable_command file_length implicit_return prefer_self_in_static_references

// MARK: - Strings

// swiftlint:disable explicit_type_interface function_parameter_count identifier_name line_length
// swiftlint:disable nesting type_body_length type_name vertical_whitespace_opening_braces
public enum L10n {
  /// %@ %@
  public static func balance(_ p1: Any, _ p2: Any) -> String {
    return L10n.tr("Localizable", "balance", String(describing: p1), String(describing: p2), fallback: "%@ %@")
  }
  /// QR Code for %@
  public static func qrCodeFor(_ p1: Any) -> String {
    return L10n.tr("Localizable", "qrCodeFor", String(describing: p1), fallback: "QR Code for %@")
  }
  public enum General {
    /// Back
    public static let back = L10n.tr("Localizable", "general.back", fallback: "Back")
    /// Cancel
    public static let cancel = L10n.tr("Localizable", "general.cancel", fallback: "Cancel")
    /// Close
    public static let close = L10n.tr("Localizable", "general.close", fallback: "Close")
    /// date not available
    public static let dateNotAvailable = L10n.tr("Localizable", "general.dateNotAvailable", fallback: "date not available")
    /// Done
    public static let done = L10n.tr("Localizable", "general.done", fallback: "Done")
    /// OK
    public static let ok = L10n.tr("Localizable", "general.ok", fallback: "OK")
    /// Send
    public static let send = L10n.tr("Localizable", "general.send", fallback: "Send")
    /// Skip
    public static let skip = L10n.tr("Localizable", "general.skip", fallback: "Skip")
    /// Unknown
    public static let unknown = L10n.tr("Localizable", "general.unknown", fallback: "Unknown")
  }
  public enum Nefs {
    /// Not enough space on disk to do synchronisation!
    public static let message = L10n.tr("Localizable", "nefs.message", fallback: "Not enough space on disk to do synchronisation!")
  }
  public enum Nighthawk {
    public enum About {
      /// Legal
      public static let legalHeader = L10n.tr("Localizable", "nighthawk.about.legalHeader", fallback: "Legal")
      /// Nighthawk Wallet is free software. Use at your own risk. The MIT license and the terms on nighthawkwallet.com apply.
      public static let legalInfo = L10n.tr("Localizable", "nighthawk.about.legalInfo", fallback: "Nighthawk Wallet is free software. Use at your own risk. The MIT license and the terms on nighthawkwallet.com apply.")
      /// Nighthawk is a privacy-focused wallet for private transfers, encrypted chat, and DAOs.
      /// 
      /// You hold the keys. Back up your recovery phrase when you create a wallet.
      /// 
      /// Private transfers and tokens, encrypted channels and direct messages, and DAO tools. Sync and chat go through Nym by default, with Tor available in Settings. The app does not collect telemetry.
      public static let message = L10n.tr("Localizable", "nighthawk.about.message", fallback: "Nighthawk is a privacy-focused wallet for private transfers, encrypted chat, and DAOs.\n\nYou hold the keys. Back up your recovery phrase when you create a wallet.\n\nPrivate transfers and tokens, encrypted channels and direct messages, and DAO tools. Sync and chat go through Nym by default, with Tor available in Settings. The app does not collect telemetry.")
      /// Open-source licenses
      public static let openSourceLicenses = L10n.tr("Localizable", "nighthawk.about.openSourceLicenses", fallback: "Open-source licenses")
      /// About
      public static let title = L10n.tr("Localizable", "nighthawk.about.title", fallback: "About")
      /// Version %@
      public static func versionOnly(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.about.versionOnly", String(describing: p1), fallback: "Version %@")
      }
      /// Version %@ (%@)
      public static func versionWithBuild(_ p1: Any, _ p2: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.about.versionWithBuild", String(describing: p1), String(describing: p2), fallback: "Version %@ (%@)")
      }
      /// View Source
      public static let viewSource = L10n.tr("Localizable", "nighthawk.about.viewSource", fallback: "View Source")
    }
    public enum App {
      public enum DeleteWallet {
        public enum Alert {
          public enum Failed {
            /// Wallet deletion failed
            public static let title = L10n.tr("Localizable", "nighthawk.app.deleteWallet.alert.failed.title", fallback: "Wallet deletion failed")
          }
        }
      }
      public enum Launch {
        public enum Alert {
          public enum Error {
            /// Error: %@ (code: %@)
            public static func message(_ p1: Any, _ p2: Any) -> String {
              return L10n.tr("Localizable", "nighthawk.app.launch.alert.error.message", String(describing: p1), String(describing: p2), fallback: "Error: %@ (code: %@)")
            }
          }
          public enum SdkInitFailed {
            /// Failed to initialize the SDK
            public static let title = L10n.tr("Localizable", "nighthawk.app.launch.alert.sdkInitFailed.title", fallback: "Failed to initialize the SDK")
          }
        }
      }
    }
    public enum Calls {
      /// Accept
      public static let accept = L10n.tr("Localizable", "nighthawk.calls.accept", fallback: "Accept")
      /// Accepted audio call
      public static let acceptedAudio = L10n.tr("Localizable", "nighthawk.calls.acceptedAudio", fallback: "Accepted audio call")
      /// Accepted video call
      public static let acceptedVideo = L10n.tr("Localizable", "nighthawk.calls.acceptedVideo", fallback: "Accepted video call")
      /// Accept video
      public static let acceptVideo = L10n.tr("Localizable", "nighthawk.calls.acceptVideo", fallback: "Accept video")
      /// Answer
      public static let answer = L10n.tr("Localizable", "nighthawk.calls.answer", fallback: "Answer")
      /// Call answered
      public static let answered = L10n.tr("Localizable", "nighthawk.calls.answered", fallback: "Call answered")
      /// Audio call
      public static let audioCall = L10n.tr("Localizable", "nighthawk.calls.audioCall", fallback: "Audio call")
      /// Audio only
      public static let audioOnly = L10n.tr("Localizable", "nighthawk.calls.audioOnly", fallback: "Audio only")
      /// Calling…
      public static let calling = L10n.tr("Localizable", "nighthawk.calls.calling", fallback: "Calling…")
      /// Video calling…
      public static let callingVideo = L10n.tr("Localizable", "nighthawk.calls.callingVideo", fallback: "Video calling…")
      /// Camera off
      public static let cameraOff = L10n.tr("Localizable", "nighthawk.calls.cameraOff", fallback: "Camera off")
      /// Camera on
      public static let cameraOn = L10n.tr("Localizable", "nighthawk.calls.cameraOn", fallback: "Camera on")
      /// Chat is offline. Wait for it to connect, then call.
      public static let chatOffline = L10n.tr("Localizable", "nighthawk.calls.chatOffline", fallback: "Chat is offline. Wait for it to connect, then call.")
      /// Connecting audio…
      public static let connectingAudio = L10n.tr("Localizable", "nighthawk.calls.connectingAudio", fallback: "Connecting audio…")
      /// Connecting video…
      public static let connectingVideo = L10n.tr("Localizable", "nighthawk.calls.connectingVideo", fallback: "Connecting video…")
      /// Call ended: the connection was lost
      public static let connectionLost = L10n.tr("Localizable", "nighthawk.calls.connectionLost", fallback: "Call ended: the connection was lost")
      /// Decline
      public static let decline = L10n.tr("Localizable", "nighthawk.calls.decline", fallback: "Decline")
      /// Call declined
      public static let declined = L10n.tr("Localizable", "nighthawk.calls.declined", fallback: "Call declined")
      /// Dismiss
      public static let dismiss = L10n.tr("Localizable", "nighthawk.calls.dismiss", fallback: "Dismiss")
      /// End
      public static let end = L10n.tr("Localizable", "nighthawk.calls.end", fallback: "End")
      /// Call ended
      public static let ended = L10n.tr("Localizable", "nighthawk.calls.ended", fallback: "Call ended")
      /// In call
      public static let inCall = L10n.tr("Localizable", "nighthawk.calls.inCall", fallback: "In call")
      /// In call · %@
      public static func inCallWith(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.calls.inCallWith", String(describing: p1), fallback: "In call · %@")
      }
      /// Incoming audio call
      public static let incomingAudio = L10n.tr("Localizable", "nighthawk.calls.incomingAudio", fallback: "Incoming audio call")
      /// Incoming video call
      public static let incomingVideo = L10n.tr("Localizable", "nighthawk.calls.incomingVideo", fallback: "Incoming video call")
      /// Allow microphone access in Settings to make calls.
      public static let micNeeded = L10n.tr("Localizable", "nighthawk.calls.micNeeded", fallback: "Allow microphone access in Settings to make calls.")
      /// Missed call
      public static let missed = L10n.tr("Localizable", "nighthawk.calls.missed", fallback: "Missed call")
      /// Missed call. %@
      public static func missedReason(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.calls.missedReason", String(describing: p1), fallback: "Missed call. %@")
      }
      /// Missed call. You and your contact need the same version of Nighthawk.
      public static let missedUpdateNeeded = L10n.tr("Localizable", "nighthawk.calls.missedUpdateNeeded", fallback: "Missed call. You and your contact need the same version of Nighthawk.")
      /// Outgoing audio call
      public static let outgoingAudio = L10n.tr("Localizable", "nighthawk.calls.outgoingAudio", fallback: "Outgoing audio call")
      /// Outgoing video call
      public static let outgoingVideo = L10n.tr("Localizable", "nighthawk.calls.outgoingVideo", fallback: "Outgoing video call")
      /// Your contact is muted
      public static let peerMuted = L10n.tr("Localizable", "nighthawk.calls.peerMuted", fallback: "Your contact is muted")
      /// Permission required
      public static let permissionRequired = L10n.tr("Localizable", "nighthawk.calls.permissionRequired", fallback: "Permission required")
      /// Direct · contact can see your IP
      public static let policyDirect = L10n.tr("Localizable", "nighthawk.calls.policyDirect", fallback: "Direct · contact can see your IP")
      /// Relayed · IP hidden
      public static let policyRelayed = L10n.tr("Localizable", "nighthawk.calls.policyRelayed", fallback: "Relayed · IP hidden")
      /// Relay preferred · direct allowed
      public static let policyRelayPreferred = L10n.tr("Localizable", "nighthawk.calls.policyRelayPreferred", fallback: "Relay preferred · direct allowed")
      /// Reconnecting… the call continues when chat is back.
      public static let reconnecting = L10n.tr("Localizable", "nighthawk.calls.reconnecting", fallback: "Reconnecting… the call continues when chat is back.")
      /// Calls need a relay server. Add one in Chat settings.
      public static let relayMissing = L10n.tr("Localizable", "nighthawk.calls.relayMissing", fallback: "Calls need a relay server. Add one in Chat settings.")
      /// Calls through Tor require a local (loopback) SOCKS proxy (127.0.0.1). Use built-in Tor or a local SOCKS host.
      public static let remoteProxyUnsupported = L10n.tr("Localizable", "nighthawk.calls.remoteProxyUnsupported", fallback: "Calls through Tor require a local (loopback) SOCKS proxy (127.0.0.1). Use built-in Tor or a local SOCKS host.")
      /// Ringing…
      public static let ringing = L10n.tr("Localizable", "nighthawk.calls.ringing", fallback: "Ringing…")
      /// Ringing · video…
      public static let ringingVideo = L10n.tr("Localizable", "nighthawk.calls.ringingVideo", fallback: "Ringing · video…")
      /// Code %@ · compare with your contact
      public static func sasCompare(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.calls.sasCompare", String(describing: p1), fallback: "Code %@ · compare with your contact")
      }
      /// Could not set up an encrypted call. The call was ended.
      public static let secureSetupFailed = L10n.tr("Localizable", "nighthawk.calls.secureSetupFailed", fallback: "Could not set up an encrypted call. The call was ended.")
      /// Call ended: somebody may have tampered with it
      public static let tampered = L10n.tr("Localizable", "nighthawk.calls.tampered", fallback: "Call ended: somebody may have tampered with it")
      /// Could not reach your contact. Check your connection and call again.
      public static let unreachable = L10n.tr("Localizable", "nighthawk.calls.unreachable", fallback: "Could not reach your contact. Check your connection and call again.")
      /// Video call
      public static let videoCall = L10n.tr("Localizable", "nighthawk.calls.videoCall", fallback: "Video call")
      /// Waiting for their video…
      public static let waitingForVideo = L10n.tr("Localizable", "nighthawk.calls.waitingForVideo", fallback: "Waiting for their video…")
    }
    public enum Chat {
      /// Active privacy route
      public static let activePrivacyRoute = L10n.tr("Localizable", "nighthawk.chat.activePrivacyRoute", fallback: "Active privacy route")
      /// Amount (DRK)
      public static let amountDrkPlaceholder = L10n.tr("Localizable", "nighthawk.chat.amountDrkPlaceholder", fallback: "Amount (DRK)")
      /// This opens http(s) outside Nym/Tor and can leak your IP.
      public static let clearnetAlertMessage = L10n.tr("Localizable", "nighthawk.chat.clearnetAlertMessage", fallback: "This opens http(s) outside Nym/Tor and can leak your IP.")
      /// Open clearnet link?
      public static let clearnetAlertTitle = L10n.tr("Localizable", "nighthawk.chat.clearnetAlertTitle", fallback: "Open clearnet link?")
      /// Copy link
      public static let clearnetCopyLink = L10n.tr("Localizable", "nighthawk.chat.clearnetCopyLink", fallback: "Copy link")
      /// Open in browser
      public static let clearnetOpenBrowser = L10n.tr("Localizable", "nighthawk.chat.clearnetOpenBrowser", fallback: "Open in browser")
      /// Connect
      public static let connect = L10n.tr("Localizable", "nighthawk.chat.connect", fallback: "Connect")
      /// Copy Message
      public static let copyMessage = L10n.tr("Localizable", "nighthawk.chat.copyMessage", fallback: "Copy Message")
      /// Could not decrypt
      public static let couldNotDecrypt = L10n.tr("Localizable", "nighthawk.chat.couldNotDecrypt", fallback: "Could not decrypt")
      /// Direct message · E2E
      public static let directE2eBadge = L10n.tr("Localizable", "nighthawk.chat.directE2eBadge", fallback: "Direct message · E2E")
      /// E2E encrypted
      public static let e2eEncrypted = L10n.tr("Localizable", "nighthawk.chat.e2eEncrypted", fallback: "E2E encrypted")
      /// IRC: %@
      public static func ircStatus(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.chat.ircStatus", String(describing: p1), fallback: "IRC: %@")
      }
      /// Lightwalletd height %@
      public static func lightwalletdHeight(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.chat.lightwalletdHeight", String(describing: p1), fallback: "Lightwalletd height %@")
      }
      /// Lightwalletd height unavailable
      public static let lightwalletdHeightUnavailable = L10n.tr("Localizable", "nighthawk.chat.lightwalletdHeightUnavailable", fallback: "Lightwalletd height unavailable")
      /// Link
      public static let link = L10n.tr("Localizable", "nighthawk.chat.link", fallback: "Link")
      /// Public Key
      public static let menuPublicKey = L10n.tr("Localizable", "nighthawk.chat.menuPublicKey", fallback: "Public Key")
      /// Message
      public static let messagePlaceholder = L10n.tr("Localizable", "nighthawk.chat.messagePlaceholder", fallback: "Message")
      /// MY PUBLIC KEY (copied)
      public static let myPublicKeyCopied = L10n.tr("Localizable", "nighthawk.chat.myPublicKeyCopied", fallback: "MY PUBLIC KEY (copied)")
      /// Check your network settings or configure Tor in Settings.
      public static let networkHint = L10n.tr("Localizable", "nighthawk.chat.networkHint", fallback: "Check your network settings or configure Tor in Settings.")
      /// New DM
      public static let newDm = L10n.tr("Localizable", "nighthawk.chat.newDm", fallback: "New DM")
      /// New messages
      public static let newMessages = L10n.tr("Localizable", "nighthawk.chat.newMessages", fallback: "New messages")
      /// Node: %@
      public static func nodeStatus(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.chat.nodeStatus", String(describing: p1), fallback: "Node: %@")
      }
      /// Tap "New DM" to exchange ChaCha20 public keys with a peer and start an encrypted conversation.
      public static let noDmContactsBody = L10n.tr("Localizable", "nighthawk.chat.noDmContactsBody", fallback: "Tap \"New DM\" to exchange ChaCha20 public keys with a peer and start an encrypted conversation.")
      /// No DM contacts
      public static let noDmContactsTitle = L10n.tr("Localizable", "nighthawk.chat.noDmContactsTitle", fallback: "No DM contacts")
      /// No messages yet
      public static let noMessages = L10n.tr("Localizable", "nighthawk.chat.noMessages", fallback: "No messages yet")
      /// Outbound peers
      public static let outboundPeers = L10n.tr("Localizable", "nighthawk.chat.outboundPeers", fallback: "Outbound peers")
      /// Pay
      public static let pay = L10n.tr("Localizable", "nighthawk.chat.pay", fallback: "Pay")
      /// Payment broadcasted
      public static let paymentBroadcasted = L10n.tr("Localizable", "nighthawk.chat.paymentBroadcasted", fallback: "Payment broadcasted")
      /// Payment confirmed
      public static let paymentConfirmed = L10n.tr("Localizable", "nighthawk.chat.paymentConfirmed", fallback: "Payment confirmed")
      /// Payment failed
      public static let paymentFailed = L10n.tr("Localizable", "nighthawk.chat.paymentFailed", fallback: "Payment failed")
      /// Sender-claimed transaction (unverified)
      public static let paymentNoticeClaimedTx = L10n.tr("Localizable", "nighthawk.chat.paymentNoticeClaimedTx", fallback: "Sender-claimed transaction (unverified)")
      /// Expired — not found on-chain
      public static let paymentNoticeExpired = L10n.tr("Localizable", "nighthawk.chat.paymentNoticeExpired", fallback: "Expired — not found on-chain")
      /// Payment notice
      public static let paymentNoticeIncoming = L10n.tr("Localizable", "nighthawk.chat.paymentNoticeIncoming", fallback: "Payment notice")
      /// Not found yet — may need a rescan
      public static let paymentNoticeMaybeMissed = L10n.tr("Localizable", "nighthawk.chat.paymentNoticeMaybeMissed", fallback: "Not found yet — may need a rescan")
      /// Payment sent
      public static let paymentNoticeOutgoing = L10n.tr("Localizable", "nighthawk.chat.paymentNoticeOutgoing", fallback: "Payment sent")
      /// Awaiting on-chain confirmation — not in balance
      public static let paymentNoticePending = L10n.tr("Localizable", "nighthawk.chat.paymentNoticePending", fallback: "Awaiting on-chain confirmation — not in balance")
      /// Sent — awaiting confirmation
      public static let paymentNoticeSent = L10n.tr("Localizable", "nighthawk.chat.paymentNoticeSent", fallback: "Sent — awaiting confirmation")
      /// Unreadable payment notice
      public static let paymentNoticeUnreadable = L10n.tr("Localizable", "nighthawk.chat.paymentNoticeUnreadable", fallback: "Unreadable payment notice")
      /// Verified on-chain (block %@)
      public static func paymentNoticeVerified(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.chat.paymentNoticeVerified", String(describing: p1), fallback: "Verified on-chain (block %@)")
      }
      /// Payment pending
      public static let paymentPending = L10n.tr("Localizable", "nighthawk.chat.paymentPending", fallback: "Payment pending")
      /// Payment request
      public static let paymentRequest = L10n.tr("Localizable", "nighthawk.chat.paymentRequest", fallback: "Payment request")
      /// Pay to address
      public static let payToAddressPlaceholder = L10n.tr("Localizable", "nighthawk.chat.payToAddressPlaceholder", fallback: "Pay to address")
      /// Peers
      public static let peers = L10n.tr("Localizable", "nighthawk.chat.peers", fallback: "Peers")
      /// Public channel · anyone can read this
      public static let publicPlaintextBadge = L10n.tr("Localizable", "nighthawk.chat.publicPlaintextBadge", fallback: "Public channel · anyone can read this")
      /// Attach anyway
      public static let publicRequestConfirm = L10n.tr("Localizable", "nighthawk.chat.publicRequestConfirm", fallback: "Attach anyway")
      /// Public # channels are plaintext. Attach this invoice anyway?
      public static let publicRequestWarning = L10n.tr("Localizable", "nighthawk.chat.publicRequestWarning", fallback: "Public # channels are plaintext. Attach this invoice anyway?")
      /// Queue %@
      public static func queueFile(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.chat.queueFile", String(describing: p1), fallback: "Queue %@")
      }
      /// Unverified chat status
      public static let receiptUnverifiedBadge = L10n.tr("Localizable", "nighthawk.chat.receiptUnverifiedBadge", fallback: "Unverified chat status")
      /// Request
      public static let request = L10n.tr("Localizable", "nighthawk.chat.request", fallback: "Request")
      /// Retry
      public static let retry = L10n.tr("Localizable", "nighthawk.chat.retry", fallback: "Retry")
      /// Bootstrapping…
      public static let routeBootstrapping = L10n.tr("Localizable", "nighthawk.chat.routeBootstrapping", fallback: "Bootstrapping…")
      /// Degraded
      public static let routeDegraded = L10n.tr("Localizable", "nighthawk.chat.routeDegraded", fallback: "Degraded")
      /// Direct (clearnet)
      public static let routeDirect = L10n.tr("Localizable", "nighthawk.chat.routeDirect", fallback: "Direct (clearnet)")
      /// Nym mixnet
      public static let routeNym = L10n.tr("Localizable", "nighthawk.chat.routeNym", fallback: "Nym mixnet")
      /// Offline
      public static let routeOffline = L10n.tr("Localizable", "nighthawk.chat.routeOffline", fallback: "Offline")
      /// Tor
      public static let routeTor = L10n.tr("Localizable", "nighthawk.chat.routeTor", fallback: "Tor")
      /// Send or request DRK
      public static let sendOrRequestDrk = L10n.tr("Localizable", "nighthawk.chat.sendOrRequestDrk", fallback: "Send or request DRK")
      /// Settings
      public static let settings = L10n.tr("Localizable", "nighthawk.chat.settings", fallback: "Settings")
      /// Share Private Pay Key
      public static let shareClueKey = L10n.tr("Localizable", "nighthawk.chat.shareClueKey", fallback: "Share Private Pay Key")
      /// This contact already has your current private pay key.
      public static let shareClueKeyAlreadyShared = L10n.tr("Localizable", "nighthawk.chat.shareClueKeyAlreadyShared", fallback: "This contact already has your current private pay key.")
      /// Sharing this key lets this contact send UnifOMR v4 payments to this address without looking it up, and links your chat identity to that payment address.
      public static let shareClueKeyNote = L10n.tr("Localizable", "nighthawk.chat.shareClueKeyNote", fallback: "Sharing this key lets this contact send UnifOMR v4 payments to this address without looking it up, and links your chat identity to that payment address.")
      /// Private pay key queued for delivery.
      public static let shareClueKeyQueued = L10n.tr("Localizable", "nighthawk.chat.shareClueKeyQueued", fallback: "Private pay key queued for delivery.")
      /// Copy public key
      public static let sharePubkeyCopy = L10n.tr("Localizable", "nighthawk.chat.sharePubkeyCopy", fallback: "Copy public key")
      /// Copies your DM public key. A keypair is created only the first time. Share it over a channel you trust. Anyone with this key can send you encrypted DMs.
      public static let sharePubkeyMessage = L10n.tr("Localizable", "nighthawk.chat.sharePubkeyMessage", fallback: "Copies your DM public key. A keypair is created only the first time. Share it over a channel you trust. Anyone with this key can send you encrypted DMs.")
      /// Share Your Public Key
      public static let sharePubkeyTitle = L10n.tr("Localizable", "nighthawk.chat.sharePubkeyTitle", fallback: "Share Your Public Key")
      /// End-to-end encrypted chat
      /// powered by the DarkFi P2P network
      public static let subtitle = L10n.tr("Localizable", "nighthawk.chat.subtitle", fallback: "End-to-end encrypted chat\npowered by the DarkFi P2P network")
      /// Tip
      public static let tip = L10n.tr("Localizable", "nighthawk.chat.tip", fallback: "Tip")
      /// DarkFi IRC
      public static let title = L10n.tr("Localizable", "nighthawk.chat.title", fallback: "DarkFi IRC")
      /// mesh
      public static let transportMesh = L10n.tr("Localizable", "nighthawk.chat.transportMesh", fallback: "mesh")
      /// session direct
      public static let transportSessionDirect = L10n.tr("Localizable", "nighthawk.chat.transportSessionDirect", fallback: "session direct")
      /// Transport: %@
      public static func transportSummary(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.chat.transportSummary", String(describing: p1), fallback: "Transport: %@")
      }
      public enum Errors {
        /// Command %@ stays on public channels. This DM is encrypted to %@.
        public static func commandStaysPublic(_ p1: Any, _ p2: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.chat.errors.commandStaysPublic", String(describing: p1), String(describing: p2), fallback: "Command %@ stays on public channels. This DM is encrypted to %@.")
        }
        /// Enter a wallet address to pay.
        public static let enterPayAddress = L10n.tr("Localizable", "nighthawk.chat.errors.enterPayAddress", fallback: "Enter a wallet address to pay.")
        /// That is not a valid fud:// link.
        public static let fudInvalid = L10n.tr("Localizable", "nighthawk.chat.errors.fudInvalid", fallback: "That is not a valid fud:// link.")
        /// File offers need Nym, Tor, or nearby mesh. Clearnet is rejected.
        public static let fudNeedsTransport = L10n.tr("Localizable", "nighthawk.chat.errors.fudNeedsTransport", fallback: "File offers need Nym, Tor, or nearby mesh. Clearnet is rejected.")
        /// File offers are off. Turn them on in Chat settings.
        public static let fudOff = L10n.tr("Localizable", "nighthawk.chat.errors.fudOff", fallback: "File offers are off. Turn them on in Chat settings.")
        /// Queued “%@”. This phone does not download the file over clearnet.
        public static func fudQueued(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.chat.errors.fudQueued", String(describing: p1), fallback: "Queued “%@”. This phone does not download the file over clearnet.")
        }
        /// Could not queue the file offer.
        public static let fudQueueFailed = L10n.tr("Localizable", "nighthawk.chat.errors.fudQueueFailed", fallback: "Could not queue the file offer.")
        /// Enter a valid contact nickname.
        public static let invalidNickname = L10n.tr("Localizable", "nighthawk.chat.errors.invalidNickname", fallback: "Enter a valid contact nickname.")
        /// Joined channel: %@
        public static func joinedChannel(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.chat.errors.joinedChannel", String(describing: p1), fallback: "Joined channel: %@")
        }
        /// Message not sent. Check your connection, then send it again.
        public static let messageNotSent = L10n.tr("Localizable", "nighthawk.chat.errors.messageNotSent", fallback: "Message not sent. Check your connection, then send it again.")
        /// Message not sent yet. It will send when chat reconnects.
        public static let messageQueued = L10n.tr("Localizable", "nighthawk.chat.errors.messageQueued", fallback: "Message not sent yet. It will send when chat reconnects.")
        /// Your nickname is now: %@
        public static func nicknameChanged(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.chat.errors.nicknameChanged", String(describing: p1), fallback: "Your nickname is now: %@")
        }
        /// Offline. The message will send when chat reconnects.
        public static let offlineWillSend = L10n.tr("Localizable", "nighthawk.chat.errors.offlineWillSend", fallback: "Offline. The message will send when chat reconnects.")
        /// Wallet address is not ready yet.
        public static let walletAddressNotReady = L10n.tr("Localizable", "nighthawk.chat.errors.walletAddressNotReady", fallback: "Wallet address is not ready yet.")
      }
      public enum NewDm {
        /// e.g. alice
        public static let contactLabelPlaceholder = L10n.tr("Localizable", "nighthawk.chat.newDm.contactLabelPlaceholder", fallback: "e.g. alice")
        /// CONTACT LABEL
        public static let contactLabelSection = L10n.tr("Localizable", "nighthawk.chat.newDm.contactLabelSection", fallback: "CONTACT LABEL")
        /// Clipboard does not contain a valid base58 public key.
        public static let errorInvalidClipboard = L10n.tr("Localizable", "nighthawk.chat.newDm.errorInvalidClipboard", fallback: "Clipboard does not contain a valid base58 public key.")
        /// Failed to generate DM keypair
        public static let errorKeygen = L10n.tr("Localizable", "nighthawk.chat.newDm.errorKeygen", fallback: "Failed to generate DM keypair")
        /// This name is already used by a contact with another key. Remove that contact first, or choose another name.
        public static let errorNameTaken = L10n.tr("Localizable", "nighthawk.chat.newDm.errorNameTaken", fallback: "This name is already used by a contact with another key. Remove that contact first, or choose another name.")
        /// Could not save this contact to the Keychain.
        public static let errorSaveKeychain = L10n.tr("Localizable", "nighthawk.chat.newDm.errorSaveKeychain", fallback: "Could not save this contact to the Keychain.")
        /// The signature of this contact card is not valid. Ask your contact for a new card.
        public static let errorSignatureInvalid = L10n.tr("Localizable", "nighthawk.chat.newDm.errorSignatureInvalid", fallback: "The signature of this contact card is not valid. Ask your contact for a new card.")
        /// This does not match a verified contact you already have. Ask your contact for a new card.
        public static let errorVerifiedConflict = L10n.tr("Localizable", "nighthawk.chat.newDm.errorVerifiedConflict", fallback: "This does not match a verified contact you already have. Ask your contact for a new card.")
        /// Generate My Keys
        public static let generateKeys = L10n.tr("Localizable", "nighthawk.chat.newDm.generateKeys", fallback: "Generate My Keys")
        /// Paste from Clipboard
        public static let pasteClipboard = L10n.tr("Localizable", "nighthawk.chat.newDm.pasteClipboard", fallback: "Paste from Clipboard")
        /// PEER'S PUBLIC KEY
        public static let peerPubkeySection = L10n.tr("Localizable", "nighthawk.chat.newDm.peerPubkeySection", fallback: "PEER'S PUBLIC KEY")
        /// Signature verified (Ed25519)
        public static let signatureVerified = L10n.tr("Localizable", "nighthawk.chat.newDm.signatureVerified", fallback: "Signature verified (Ed25519)")
        /// Start DM
        public static let startDm = L10n.tr("Localizable", "nighthawk.chat.newDm.startDm", fallback: "Start DM")
        /// Exchange public keys with your peer to start an end-to-end encrypted DM using ChaCha20.
        public static let subtitle = L10n.tr("Localizable", "nighthawk.chat.newDm.subtitle", fallback: "Exchange public keys with your peer to start an end-to-end encrypted DM using ChaCha20.")
        /// New DM Conversation
        public static let title = L10n.tr("Localizable", "nighthawk.chat.newDm.title", fallback: "New DM Conversation")
        /// Unsigned DM key: no verified identity
        public static let unsignedImport = L10n.tr("Localizable", "nighthawk.chat.newDm.unsignedImport", fallback: "Unsigned DM key: no verified identity")
      }
      public enum Slash {
        ///   /clear — Clear messages in current view
        public static let helpClear = L10n.tr("Localizable", "nighthawk.chat.slash.helpClear", fallback: "  /clear — Clear messages in current view")
        /// Available DarkIRC commands:
        public static let helpHeader = L10n.tr("Localizable", "nighthawk.chat.slash.helpHeader", fallback: "Available DarkIRC commands:")
        ///   /help — Show this help message
        public static let helpHelp = L10n.tr("Localizable", "nighthawk.chat.slash.helpHelp", fallback: "  /help — Show this help message")
        ///   /join <#channel> — Join or switch to channel
        public static let helpJoin = L10n.tr("Localizable", "nighthawk.chat.slash.helpJoin", fallback: "  /join <#channel> — Join or switch to channel")
        ///   /me <action> — Send action message (* nick action)
        public static let helpMe = L10n.tr("Localizable", "nighthawk.chat.slash.helpMe", fallback: "  /me <action> — Send action message (* nick action)")
        ///   /msg <target> <text> — Send message to channel or nick
        public static let helpMsg = L10n.tr("Localizable", "nighthawk.chat.slash.helpMsg", fallback: "  /msg <target> <text> — Send message to channel or nick")
        ///   /nick <name> — Change nickname (1–24 characters)
        public static let helpNick = L10n.tr("Localizable", "nighthawk.chat.slash.helpNick", fallback: "  /nick <name> — Change nickname (1–24 characters)")
        ///   /part — Leave current channel
        public static let helpPart = L10n.tr("Localizable", "nighthawk.chat.slash.helpPart", fallback: "  /part — Leave current channel")
        /// Invalid nickname. Usage: /nick <name> (1–24 alphanumeric/underscore characters)
        public static let invalidNick = L10n.tr("Localizable", "nighthawk.chat.slash.invalidNick", fallback: "Invalid nickname. Usage: /nick <name> (1–24 alphanumeric/underscore characters)")
        /// Unknown command '%@'. Type /help for DarkIRC commands.
        public static func unknownCommand(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.chat.slash.unknownCommand", String(describing: p1), fallback: "Unknown command '%@'. Type /help for DarkIRC commands.")
        }
        /// Usage: /join <#channel>
        public static let usageJoin = L10n.tr("Localizable", "nighthawk.chat.slash.usageJoin", fallback: "Usage: /join <#channel>")
        /// Usage: /me <action>
        public static let usageMe = L10n.tr("Localizable", "nighthawk.chat.slash.usageMe", fallback: "Usage: /me <action>")
        /// Usage: /msg <target> <message>
        public static let usageMsg = L10n.tr("Localizable", "nighthawk.chat.slash.usageMsg", fallback: "Usage: /msg <target> <message>")
        /// DM commands: /me <action>, /clear, /help. Messages are encrypted to %@.
        public static func dmHelp(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.chat.slash.dmHelp", String(describing: p1), fallback: "DM commands: /me <action>, /clear, /help. Messages are encrypted to %@.")
        }
      }
      public enum Status {
        /// Connected
        public static let connected = L10n.tr("Localizable", "nighthawk.chat.status.connected", fallback: "Connected")
        /// Connected (direct)
        public static let connectedDirect = L10n.tr("Localizable", "nighthawk.chat.status.connectedDirect", fallback: "Connected (direct)")
        /// Connected (Nym)
        public static let connectedNym = L10n.tr("Localizable", "nighthawk.chat.status.connectedNym", fallback: "Connected (Nym)")
        /// Connected (Tor)
        public static let connectedTor = L10n.tr("Localizable", "nighthawk.chat.status.connectedTor", fallback: "Connected (Tor)")
        /// Connecting…
        public static let connecting = L10n.tr("Localizable", "nighthawk.chat.status.connecting", fallback: "Connecting…")
        /// Disconnecting…
        public static let disconnecting = L10n.tr("Localizable", "nighthawk.chat.status.disconnecting", fallback: "Disconnecting…")
        /// Chat could not connect. Check your network, then tap Retry.
        public static let failed = L10n.tr("Localizable", "nighthawk.chat.status.failed", fallback: "Chat could not connect. Check your network, then tap Retry.")
        /// Failed
        public static let failedShort = L10n.tr("Localizable", "nighthawk.chat.status.failedShort", fallback: "Failed")
        /// Loading chat history…
        public static let loadingHistory = L10n.tr("Localizable", "nighthawk.chat.status.loadingHistory", fallback: "Loading chat history…")
        /// Looking for peers…
        public static let lookingForPeers = L10n.tr("Localizable", "nighthawk.chat.status.lookingForPeers", fallback: "Looking for peers…")
        /// Not connected
        public static let notConnected = L10n.tr("Localizable", "nighthawk.chat.status.notConnected", fallback: "Not connected")
        /// Nym is not connected. Check Nym in Settings, then tap Retry.
        public static let nymNotConnected = L10n.tr("Localizable", "nighthawk.chat.status.nymNotConnected", fallback: "Nym is not connected. Check Nym in Settings, then tap Retry.")
        /// Chat is off. Tap Connect to start it.
        public static let off = L10n.tr("Localizable", "nighthawk.chat.status.off", fallback: "Chat is off. Tap Connect to start it.")
        /// Ready
        public static let ready = L10n.tr("Localizable", "nighthawk.chat.status.ready", fallback: "Ready")
        /// Starting chat…
        public static let starting = L10n.tr("Localizable", "nighthawk.chat.status.starting", fallback: "Starting chat…")
        /// Syncing…
        public static let syncing = L10n.tr("Localizable", "nighthawk.chat.status.syncing", fallback: "Syncing…")
        /// Syncing messages…
        public static let syncingMessages = L10n.tr("Localizable", "nighthawk.chat.status.syncingMessages", fallback: "Syncing messages…")
        /// Tor is not reachable. Check Tor in Settings, then tap Retry.
        public static let torUnreachable = L10n.tr("Localizable", "nighthawk.chat.status.torUnreachable", fallback: "Tor is not reachable. Check Tor in Settings, then tap Retry.")
        /// Waiting for Nym…
        public static let waitingForNym = L10n.tr("Localizable", "nighthawk.chat.status.waitingForNym", fallback: "Waiting for Nym…")
        /// Waiting for Tor…
        public static let waitingForTor = L10n.tr("Localizable", "nighthawk.chat.status.waitingForTor", fallback: "Waiting for Tor…")
        /// %@ (%@s)
        public static func withSeconds(_ p1: Any, _ p2: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.chat.status.withSeconds", String(describing: p1), String(describing: p2), fallback: "%@ (%@s)")
        }
      }
    }
    public enum ContactCard {
      /// Capabilities
      public static let capabilities = L10n.tr("Localizable", "nighthawk.contactCard.capabilities", fallback: "Capabilities")
      /// Capabilities: %@
      public static func capabilitiesList(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.contactCard.capabilitiesList", String(describing: p1), fallback: "Capabilities: %@")
      }
      /// Clear
      public static let clear = L10n.tr("Localizable", "nighthawk.contactCard.clear", fallback: "Clear")
      /// Contact info
      public static let contactInfo = L10n.tr("Localizable", "nighthawk.contactCard.contactInfo", fallback: "Contact info")
      /// Copied
      public static let copied = L10n.tr("Localizable", "nighthawk.contactCard.copied", fallback: "Copied")
      /// Copy card
      public static let copyCard = L10n.tr("Localizable", "nighthawk.contactCard.copyCard", fallback: "Copy card")
      /// Copy Nighthawk ID
      public static let copyNighthawkId = L10n.tr("Localizable", "nighthawk.contactCard.copyNighthawkId", fallback: "Copy Nighthawk ID")
      /// Delete thread
      public static let deleteThread = L10n.tr("Localizable", "nighthawk.contactCard.deleteThread", fallback: "Delete thread")
      /// Remove “%@” and delete all messages with this contact?
      public static func deleteThreadConfirm(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.contactCard.deleteThreadConfirm", String(describing: p1), fallback: "Remove “%@” and delete all messages with this contact?")
      }
      /// DM key: %@
      public static func dmKey(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.contactCard.dmKey", String(describing: p1), fallback: "DM key: %@")
      }
      /// My Nighthawk card
      public static let myCard = L10n.tr("Localizable", "nighthawk.contactCard.myCard", fallback: "My Nighthawk card")
      /// Nighthawk ID
      public static let nighthawkId = L10n.tr("Localizable", "nighthawk.contactCard.nighthawkId", fallback: "Nighthawk ID")
      /// nighthawk://card link or DM public key
      public static let pastePlaceholder = L10n.tr("Localizable", "nighthawk.contactCard.pastePlaceholder", fallback: "nighthawk://card link or DM public key")
      /// Nighthawk ID: %@
      public static func peerNighthawkId(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.contactCard.peerNighthawkId", String(describing: p1), fallback: "Nighthawk ID: %@")
      }
      /// Post-quantum, verified card
      public static let pqVerified = L10n.tr("Localizable", "nighthawk.contactCard.pqVerified", fallback: "Post-quantum, verified card")
      /// Safety number
      public static let safetyNumber = L10n.tr("Localizable", "nighthawk.contactCard.safetyNumber", fallback: "Safety number")
      /// Share
      public static let share = L10n.tr("Localizable", "nighthawk.contactCard.share", fallback: "Share")
      /// Share my contact card
      public static let shareMine = L10n.tr("Localizable", "nighthawk.contactCard.shareMine", fallback: "Share my contact card")
      /// Not verified. Only a signed Nighthawk card shows a safety number.
      public static let unverified = L10n.tr("Localizable", "nighthawk.contactCard.unverified", fallback: "Not verified. Only a signed Nighthawk card shows a safety number.")
      /// Your Nighthawk ID: %@
      public static func yourNighthawkId(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.contactCard.yourNighthawkId", String(describing: p1), fallback: "Your Nighthawk ID: %@")
      }
    }
    public enum DaoHub {
      /// About this DAO
      public static let aboutDao = L10n.tr("Localizable", "nighthawk.daoHub.aboutDao", fallback: "About this DAO")
      /// Add funds
      public static let addFunds = L10n.tr("Localizable", "nighthawk.daoHub.addFunds", fallback: "Add funds")
      /// Amount
      public static let amount = L10n.tr("Localizable", "nighthawk.daoHub.amount", fallback: "Amount")
      /// Block %@
      public static func block(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.block", String(describing: p1), fallback: "Block %@")
      }
      /// Screen recording or screenshot detected. Secret hidden.
      public static let captured = L10n.tr("Localizable", "nighthawk.daoHub.captured", fallback: "Screen recording or screenshot detected. Secret hidden.")
      /// Close
      public static let close = L10n.tr("Localizable", "nighthawk.daoHub.close", fallback: "Close")
      /// Closes in about %@, at block %@
      public static func closesIn(_ p1: Any, _ p2: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.closesIn", String(describing: p1), String(describing: p2), fallback: "Closes in about %@, at block %@")
      }
      /// Closes in under an hour, at block %@
      public static func closesSoon(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.closesSoon", String(describing: p1), fallback: "Closes in under an hour, at block %@")
      }
      /// Propose
      public static let confirmPropose = L10n.tr("Localizable", "nighthawk.daoHub.confirmPropose", fallback: "Propose")
      /// Continue
      public static let `continue` = L10n.tr("Localizable", "nighthawk.daoHub.continue", fallback: "Continue")
      /// Copy
      public static let copy = L10n.tr("Localizable", "nighthawk.daoHub.copy", fallback: "Copy")
      /// Create DAO
      public static let createDao = L10n.tr("Localizable", "nighthawk.daoHub.createDao", fallback: "Create DAO")
      /// This wallet keeps all six DAO keys. Share access with members from the DAO page once it is on chain.
      public static let createNote = L10n.tr("Localizable", "nighthawk.daoHub.createNote", fallback: "This wallet keeps all six DAO keys. Share access with members from the DAO page once it is on chain.")
      /// Create a token
      public static let createToken = L10n.tr("Localizable", "nighthawk.daoHub.createToken", fallback: "Create a token")
      /// Custom: %@
      public static func customDuration(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.customDuration", String(describing: p1), fallback: "Custom: %@")
      }
      /// DAO
      public static let dao = L10n.tr("Localizable", "nighthawk.daoHub.dao", fallback: "DAO")
      /// DAO ID
      public static let daoId = L10n.tr("Localizable", "nighthawk.daoHub.daoId", fallback: "DAO ID")
      /// DAO not found
      public static let daoNotFound = L10n.tr("Localizable", "nighthawk.daoHub.daoNotFound", fallback: "DAO not found")
      /// The network has not confirmed this DAO yet. Funding and proposals open once it does.
      public static let daoPendingHint = L10n.tr("Localizable", "nighthawk.daoHub.daoPendingHint", fallback: "The network has not confirmed this DAO yet. Funding and proposals open once it does.")
      /// %@ days
      public static func days(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.days", String(describing: p1), fallback: "%@ days")
      }
      /// Details
      public static let details = L10n.tr("Localizable", "nighthawk.daoHub.details", fallback: "Details")
      /// Done
      public static let done = L10n.tr("Localizable", "nighthawk.daoHub.done", fallback: "Done")
      /// The network counts voting time in 4-hour blocks from the start of the current one, so a vote can close sooner than the option says. Each option shows when it really closes. When voting ends, a member with the pay-out key pays the proposal if it passed. Times are estimates from block height.
      public static let durationHint = L10n.tr("Localizable", "nighthawk.daoHub.durationHint", fallback: "The network counts voting time in 4-hour blocks from the start of the current one, so a vote can close sooner than the option says. Each option shows when it really closes. When voting ends, a member with the pay-out key pays the proposal if it passed. Times are estimates from block height.")
      /// Early pay-out quorum
      public static let earlyQuorum = L10n.tr("Localizable", "nighthawk.daoHub.earlyQuorum", fallback: "Early pay-out quorum")
      /// Votes that let a proposal pay before voting ends. Leave blank to use the quorum.
      public static let earlyQuorumHint = L10n.tr("Localizable", "nighthawk.daoHub.earlyQuorumHint", fallback: "Votes that let a proposal pay before voting ends. Leave blank to use the quorum.")
      /// Start a DAO, or import one a member shared with you.
      public static let emptyBody = L10n.tr("Localizable", "nighthawk.daoHub.emptyBody", fallback: "Start a DAO, or import one a member shared with you.")
      /// No DAOs yet
      public static let emptyTitle = L10n.tr("Localizable", "nighthawk.daoHub.emptyTitle", fallback: "No DAOs yet")
      /// Voting is still open. Paying now needs the early pay-out key and the early quorum.
      public static let execEarlyNote = L10n.tr("Localizable", "nighthawk.daoHub.execEarlyNote", fallback: "Voting is still open. Paying now needs the early pay-out key and the early quorum.")
      /// The treasury pays only if the proposal passed. If it did not, the payment is refused.
      public static let execNote = L10n.tr("Localizable", "nighthawk.daoHub.execNote", fallback: "The treasury pays only if the proposal passed. If it did not, the payment is refused.")
      /// Pay-out transaction
      public static let execTx = L10n.tr("Localizable", "nighthawk.daoHub.execTx", fallback: "Pay-out transaction")
      /// Nothing was sent. Check your balance and connection, then try again.
      public static let failedHint = L10n.tr("Localizable", "nighthawk.daoHub.failedHint", fallback: "Nothing was sent. Check your balance and connection, then try again.")
      /// Didn't go through
      public static let failedTitle = L10n.tr("Localizable", "nighthawk.daoHub.failedTitle", fallback: "Didn't go through")
      /// You can follow this proposal. Voting and paying out need keys a DAO owner can share with you.
      public static let followOnly = L10n.tr("Localizable", "nighthawk.daoHub.followOnly", fallback: "You can follow this proposal. Voting and paying out need keys a DAO owner can share with you.")
      /// No one can issue more %@ after this. It cannot be undone.
      public static func freezeMessage(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.freezeMessage", String(describing: p1), fallback: "No one can issue more %@ after this. It cannot be undone.")
      }
      /// Freeze supply
      public static let freezeSupply = L10n.tr("Localizable", "nighthawk.daoHub.freezeSupply", fallback: "Freeze supply")
      /// Freeze supply?
      public static let freezeTitle = L10n.tr("Localizable", "nighthawk.daoHub.freezeTitle", fallback: "Freeze supply?")
      /// From
      public static let from = L10n.tr("Localizable", "nighthawk.daoHub.from", fallback: "From")
      /// Coins you add leave the treasury only through a proposal members pass.
      public static let fundHint = L10n.tr("Localizable", "nighthawk.daoHub.fundHint", fallback: "Coins you add leave the treasury only through a proposal members pass.")
      /// Coins in the treasury leave only through a proposal members pass.
      public static let fundNote = L10n.tr("Localizable", "nighthawk.daoHub.fundNote", fallback: "Coins in the treasury leave only through a proposal members pass.")
      /// Governance token
      public static let governanceToken = L10n.tr("Localizable", "nighthawk.daoHub.governanceToken", fallback: "Governance token")
      /// Members vote with this token. Create one under Governance tokens on the DAO tab first if you need it.
      public static let governanceTokenHint = L10n.tr("Localizable", "nighthawk.daoHub.governanceTokenHint", fallback: "Members vote with this token. Create one under Governance tokens on the DAO tab first if you need it.")
      /// Governance tokens
      public static let governanceTokens = L10n.tr("Localizable", "nighthawk.daoHub.governanceTokens", fallback: "Governance tokens")
      /// Tokens this wallet can issue. Give them to members so they can vote.
      public static let governanceTokensHint = L10n.tr("Localizable", "nighthawk.daoHub.governanceTokensHint", fallback: "Tokens this wallet can issue. Give them to members so they can vote.")
      /// Voting ended
      public static let groupEnded = L10n.tr("Localizable", "nighthawk.daoHub.groupEnded", fallback: "Voting ended")
      /// Paid
      public static let groupPaid = L10n.tr("Localizable", "nighthawk.daoHub.groupPaid", fallback: "Paid")
      /// Waiting for the network
      public static let groupPending = L10n.tr("Localizable", "nighthawk.daoHub.groupPending", fallback: "Waiting for the network")
      /// Voting now
      public static let groupVoting = L10n.tr("Localizable", "nighthawk.daoHub.groupVoting", fallback: "Voting now")
      /// %@ hours
      public static func hours(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.hours", String(describing: p1), fallback: "%@ hours")
      }
      /// How long can members vote?
      public static let howLongToVote = L10n.tr("Localizable", "nighthawk.daoHub.howLongToVote", fallback: "How long can members vote?")
      /// How much to add?
      public static let howMuchToAdd = L10n.tr("Localizable", "nighthawk.daoHub.howMuchToAdd", fallback: "How much to add?")
      /// How much to pay?
      public static let howMuchToPay = L10n.tr("Localizable", "nighthawk.daoHub.howMuchToPay", fallback: "How much to pay?")
      /// Shared treasuries run by private votes. Propose a payment, vote, and pay out, each with a review before anything is sent.
      public static let hubIntro = L10n.tr("Localizable", "nighthawk.daoHub.hubIntro", fallback: "Shared treasuries run by private votes. Propose a payment, vote, and pay out, each with a review before anything is sent.")
      /// Import DAO
      public static let importDao = L10n.tr("Localizable", "nighthawk.daoHub.importDao", fallback: "Import DAO")
      /// DAO imported.
      public static let imported = L10n.tr("Localizable", "nighthawk.daoHub.imported", fallback: "DAO imported.")
      /// Paste the DAO file a member shared. The keys in it decide what you can do.
      public static let importHint = L10n.tr("Localizable", "nighthawk.daoHub.importHint", fallback: "Paste the DAO file a member shared. The keys in it decide what you can do.")
      /// DAO file
      public static let importToml = L10n.tr("Localizable", "nighthawk.daoHub.importToml", fallback: "DAO file")
      /// New tokens go to this address. The chain stores 8 decimals.
      public static let issueHint = L10n.tr("Localizable", "nighthawk.daoHub.issueHint", fallback: "New tokens go to this address. The chain stores 8 decimals.")
      /// Issue more
      public static let issueMore = L10n.tr("Localizable", "nighthawk.daoHub.issueMore", fallback: "Issue more")
      /// That is more than you have.
      public static let moreThanYouHave = L10n.tr("Localizable", "nighthawk.daoHub.moreThanYouHave", fallback: "That is more than you have.")
      /// Name
      public static let name = L10n.tr("Localizable", "nighthawk.daoHub.name", fallback: "Name")
      /// Name and token
      public static let nameAndToken = L10n.tr("Localizable", "nighthawk.daoHub.nameAndToken", fallback: "Name and token")
      /// Garden club
      public static let namePlaceholder = L10n.tr("Localizable", "nighthawk.daoHub.namePlaceholder", fallback: "Garden club")
      /// Ready to pay out
      public static let needsPayout = L10n.tr("Localizable", "nighthawk.daoHub.needsPayout", fallback: "Ready to pay out")
      /// Your vote is missing
      public static let needsVote = L10n.tr("Localizable", "nighthawk.daoHub.needsVote", fallback: "Your vote is missing")
      /// Needs you
      public static let needsYou = L10n.tr("Localizable", "nighthawk.daoHub.needsYou", fallback: "Needs you")
      /// Network fee
      public static let networkFee = L10n.tr("Localizable", "nighthawk.daoHub.networkFee", fallback: "Network fee")
      /// Paid in DRK from your wallet
      public static let networkFeeValue = L10n.tr("Localizable", "nighthawk.daoHub.networkFeeValue", fallback: "Paid in DRK from your wallet")
      /// This wallet sees that a payment was proposed. The amount and recipient stay with the wallet that proposed it.
      public static let noPaymentDetails = L10n.tr("Localizable", "nighthawk.daoHub.noPaymentDetails", fallback: "This wallet sees that a payment was proposed. The amount and recipient stay with the wallet that proposed it.")
      /// No proposals yet.
      public static let noProposals = L10n.tr("Localizable", "nighthawk.daoHub.noProposals", fallback: "No proposals yet.")
      /// No proposals yet. Propose a payment to start a vote.
      public static let noProposalsCanPropose = L10n.tr("Localizable", "nighthawk.daoHub.noProposalsCanPropose", fallback: "No proposals yet. Propose a payment to start a vote.")
      /// Did not pass
      public static let notPassed = L10n.tr("Localizable", "nighthawk.daoHub.notPassed", fallback: "Did not pass")
      /// Not passing so far
      public static let notPassing = L10n.tr("Localizable", "nighthawk.daoHub.notPassing", fallback: "Not passing so far")
      /// Not scanned yet
      public static let notScannedYet = L10n.tr("Localizable", "nighthawk.daoHub.notScannedYet", fallback: "Not scanned yet")
      /// No votes yet
      public static let noVotesYet = L10n.tr("Localizable", "nighthawk.daoHub.noVotesYet", fallback: "No votes yet")
      /// On chain since
      public static let onChainSince = L10n.tr("Localizable", "nighthawk.daoHub.onChainSince", fallback: "On chain since")
      /// 1 day
      public static let oneDay = L10n.tr("Localizable", "nighthawk.daoHub.oneDay", fallback: "1 day")
      /// 1 hour
      public static let oneHourOrLess = L10n.tr("Localizable", "nighthawk.daoHub.oneHourOrLess", fallback: "1 hour")
      /// 1 payment
      public static let onePayment = L10n.tr("Localizable", "nighthawk.daoHub.onePayment", fallback: "1 payment")
      /// Votes open: %@
      public static func openVotes(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.openVotes", String(describing: p1), fallback: "Votes open: %@")
      }
      /// Paid at
      public static let paidAt = L10n.tr("Localizable", "nighthawk.daoHub.paidAt", fallback: "Paid at")
      /// Passed
      public static let passed = L10n.tr("Localizable", "nighthawk.daoHub.passed", fallback: "Passed")
      /// Passes when
      public static let passesWhen = L10n.tr("Localizable", "nighthawk.daoHub.passesWhen", fallback: "Passes when")
      /// Passing so far
      public static let passing = L10n.tr("Localizable", "nighthawk.daoHub.passing", fallback: "Passing so far")
      /// Paste
      public static let paste = L10n.tr("Localizable", "nighthawk.daoHub.paste", fallback: "Paste")
      /// You can pay out once the vote passes.
      public static let payAfterPass = L10n.tr("Localizable", "nighthawk.daoHub.payAfterPass", fallback: "You can pay out once the vote passes.")
      /// Pay out
      public static let payOut = L10n.tr("Localizable", "nighthawk.daoHub.payOut", fallback: "Pay out")
      /// Pay out early
      public static let payOutEarly = L10n.tr("Localizable", "nighthawk.daoHub.payOutEarly", fallback: "Pay out early")
      /// Needs the early pay-out key and enough votes to meet the early quorum.
      public static let payOutEarlyHint = L10n.tr("Localizable", "nighthawk.daoHub.payOutEarlyHint", fallback: "Needs the early pay-out key and enough votes to meet the early quorum.")
      /// Only a wallet with this proposal's payment details can pay it out, usually the one that proposed it.
      public static let payOutNeedsDetails = L10n.tr("Localizable", "nighthawk.daoHub.payOutNeedsDetails", fallback: "Only a wallet with this proposal's payment details can pay it out, usually the one that proposed it.")
      /// Pay %@ %@
      public static func payTitle(_ p1: Any, _ p2: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.payTitle", String(describing: p1), String(describing: p2), fallback: "Pay %@ %@")
      }
      /// Pay to
      public static let payTo = L10n.tr("Localizable", "nighthawk.daoHub.payTo", fallback: "Pay to")
      /// Voting ended
      public static let phaseEnded = L10n.tr("Localizable", "nighthawk.daoHub.phaseEnded", fallback: "Voting ended")
      /// Ready to pay out if it passed.
      public static let phaseEndedDetail = L10n.tr("Localizable", "nighthawk.daoHub.phaseEndedDetail", fallback: "Ready to pay out if it passed.")
      /// Paid
      public static let phasePaid = L10n.tr("Localizable", "nighthawk.daoHub.phasePaid", fallback: "Paid")
      /// The treasury has paid this proposal.
      public static let phasePaidDetail = L10n.tr("Localizable", "nighthawk.daoHub.phasePaidDetail", fallback: "The treasury has paid this proposal.")
      /// Waiting for the network
      public static let phasePending = L10n.tr("Localizable", "nighthawk.daoHub.phasePending", fallback: "Waiting for the network")
      /// Voting opens once the network confirms the proposal.
      public static let phasePendingDetail = L10n.tr("Localizable", "nighthawk.daoHub.phasePendingDetail", fallback: "Voting opens once the network confirms the proposal.")
      /// Waiting for the network to confirm this DAO.
      public static let phasePendingDetailDao = L10n.tr("Localizable", "nighthawk.daoHub.phasePendingDetailDao", fallback: "Waiting for the network to confirm this DAO.")
      /// Voting now
      public static let phaseVoting = L10n.tr("Localizable", "nighthawk.daoHub.phaseVoting", fallback: "Voting now")
      /// Voting closes in about %@.
      public static func phaseVotingDetail(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.phaseVotingDetail", String(describing: p1), fallback: "Voting closes in about %@.")
      }
      /// Voting is open.
      public static let phaseVotingDetailUnknown = L10n.tr("Localizable", "nighthawk.daoHub.phaseVotingDetailUnknown", fallback: "Voting is open.")
      /// Proposal
      public static let proposal = L10n.tr("Localizable", "nighthawk.daoHub.proposal", fallback: "Proposal")
      /// Proposal ID
      public static let proposalId = L10n.tr("Localizable", "nighthawk.daoHub.proposalId", fallback: "Proposal ID")
      /// Proposal not found
      public static let proposalNotFound = L10n.tr("Localizable", "nighthawk.daoHub.proposalNotFound", fallback: "Proposal not found")
      /// Proposals
      public static let proposals = L10n.tr("Localizable", "nighthawk.daoHub.proposals", fallback: "Proposals")
      /// Proposed at
      public static let proposedAt = L10n.tr("Localizable", "nighthawk.daoHub.proposedAt", fallback: "Proposed at")
      /// Members vote privately. The treasury pays only after the vote passes.
      public static let proposeNote = L10n.tr("Localizable", "nighthawk.daoHub.proposeNote", fallback: "Members vote privately. The treasury pays only after the vote passes.")
      /// Propose a payment
      public static let proposePayment = L10n.tr("Localizable", "nighthawk.daoHub.proposePayment", fallback: "Propose a payment")
      /// Proposer minimum
      public static let proposerMinimum = L10n.tr("Localizable", "nighthawk.daoHub.proposerMinimum", fallback: "Proposer minimum")
      /// Governance tokens a member needs to propose a payment.
      public static let proposerMinimumHint = L10n.tr("Localizable", "nighthawk.daoHub.proposerMinimumHint", fallback: "Governance tokens a member needs to propose a payment.")
      /// Proposal transaction
      public static let proposeTx = L10n.tr("Localizable", "nighthawk.daoHub.proposeTx", fallback: "Proposal transaction")
      /// Building zero-knowledge proofs can take a minute. Keep Nighthawk open.
      public static let provingHint = L10n.tr("Localizable", "nighthawk.daoHub.provingHint", fallback: "Building zero-knowledge proofs can take a minute. Keep Nighthawk open.")
      /// Recipient
      public static let recipient = L10n.tr("Localizable", "nighthawk.daoHub.recipient", fallback: "Recipient")
      /// Use a DarkFi address. The payment goes there only if members vote yes.
      public static let recipientHint = L10n.tr("Localizable", "nighthawk.daoHub.recipientHint", fallback: "Use a DarkFi address. The payment goes there only if members vote yes.")
      /// This is not a DarkFi address for this network.
      public static let recipientInvalid = L10n.tr("Localizable", "nighthawk.daoHub.recipientInvalid", fallback: "This is not a DarkFi address for this network.")
      /// DarkFi address
      public static let recipientPlaceholder = L10n.tr("Localizable", "nighthawk.daoHub.recipientPlaceholder", fallback: "DarkFi address")
      /// DAO
      public static let resultDao = L10n.tr("Localizable", "nighthawk.daoHub.resultDao", fallback: "DAO")
      /// Review
      public static let review = L10n.tr("Localizable", "nighthawk.daoHub.review", fallback: "Review")
      /// This code holds DAO keys. Show it only to the member it is for.
      public static let roleExportHint = L10n.tr("Localizable", "nighthawk.daoHub.roleExportHint", fallback: "This code holds DAO keys. Show it only to the member it is for.")
      /// Share access
      public static let roleExportTitle = L10n.tr("Localizable", "nighthawk.daoHub.roleExportTitle", fallback: "Share access")
      /// pay out
      public static let rolePay = L10n.tr("Localizable", "nighthawk.daoHub.rolePay", fallback: "pay out")
      /// propose
      public static let rolePropose = L10n.tr("Localizable", "nighthawk.daoHub.rolePropose", fallback: "propose")
      /// View only
      public static let roleViewOnly = L10n.tr("Localizable", "nighthawk.daoHub.roleViewOnly", fallback: "View only")
      /// vote
      public static let roleVote = L10n.tr("Localizable", "nighthawk.daoHub.roleVote", fallback: "vote")
      /// Quorum %@ · passes at %@%% yes
      public static func rulesSummary(_ p1: Any, _ p2: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.rulesSummary", String(describing: p1), String(describing: p2), fallback: "Quorum %@ · passes at %@%% yes")
      }
      /// Seen on chain
      public static let seenOnChain = L10n.tr("Localizable", "nighthawk.daoHub.seenOnChain", fallback: "Seen on chain")
      /// These DAOs exist on chain, but this wallet has no keys for them. Import a DAO file to use one.
      public static let seenOnChainHint = L10n.tr("Localizable", "nighthawk.daoHub.seenOnChainHint", fallback: "These DAOs exist on chain, but this wallet has no keys for them. Import a DAO file to use one.")
      /// Creating DAO
      public static let sendingCreate = L10n.tr("Localizable", "nighthawk.daoHub.sendingCreate", fallback: "Creating DAO")
      /// Paying out
      public static let sendingExec = L10n.tr("Localizable", "nighthawk.daoHub.sendingExec", fallback: "Paying out")
      /// Adding funds
      public static let sendingFund = L10n.tr("Localizable", "nighthawk.daoHub.sendingFund", fallback: "Adding funds")
      /// Proposing
      public static let sendingPropose = L10n.tr("Localizable", "nighthawk.daoHub.sendingPropose", fallback: "Proposing")
      /// Casting vote
      public static let sendingVote = L10n.tr("Localizable", "nighthawk.daoHub.sendingVote", fallback: "Casting vote")
      /// Share access
      public static let shareAccess = L10n.tr("Localizable", "nighthawk.daoHub.shareAccess", fallback: "Share access")
      /// Full copy
      public static let shareAll = L10n.tr("Localizable", "nighthawk.daoHub.shareAll", fallback: "Full copy")
      /// Every key, including pay-out. Only for co-owners.
      public static let shareAllHint = L10n.tr("Localizable", "nighthawk.daoHub.shareAllHint", fallback: "Every key, including pay-out. Only for co-owners.")
      /// Pay-out member
      public static let shareExecutor = L10n.tr("Localizable", "nighthawk.daoHub.shareExecutor", fallback: "Pay-out member")
      /// Can see votes and pay out passed proposals.
      public static let shareExecutorHint = L10n.tr("Localizable", "nighthawk.daoHub.shareExecutorHint", fallback: "Can see votes and pay out passed proposals.")
      /// Show a QR code a member scans to import this DAO. Each choice shares only the keys that role needs.
      public static let shareHint = L10n.tr("Localizable", "nighthawk.daoHub.shareHint", fallback: "Show a QR code a member scans to import this DAO. Each choice shares only the keys that role needs.")
      /// Proposer
      public static let shareProposer = L10n.tr("Localizable", "nighthawk.daoHub.shareProposer", fallback: "Proposer")
      /// Can propose payments and see the treasury.
      public static let shareProposerHint = L10n.tr("Localizable", "nighthawk.daoHub.shareProposerHint", fallback: "Can propose payments and see the treasury.")
      /// Voter
      public static let shareVoter = L10n.tr("Localizable", "nighthawk.daoHub.shareVoter", fallback: "Voter")
      /// Can see proposals and vote.
      public static let shareVoterHint = L10n.tr("Localizable", "nighthawk.daoHub.shareVoterHint", fallback: "Can see proposals and vote.")
      /// Start a DAO
      public static let startDao = L10n.tr("Localizable", "nighthawk.daoHub.startDao", fallback: "Start a DAO")
      /// Proposed
      public static let stepProposed = L10n.tr("Localizable", "nighthawk.daoHub.stepProposed", fallback: "Proposed")
      /// Result
      public static let stepResult = L10n.tr("Localizable", "nighthawk.daoHub.stepResult", fallback: "Result")
      /// DAO created
      public static let successCreate = L10n.tr("Localizable", "nighthawk.daoHub.successCreate", fallback: "DAO created")
      /// It opens for funding once the network confirms it. Share access with members from the DAO page.
      public static let successCreateBody = L10n.tr("Localizable", "nighthawk.daoHub.successCreateBody", fallback: "It opens for funding once the network confirms it. Share access with members from the DAO page.")
      /// Payment sent
      public static let successExec = L10n.tr("Localizable", "nighthawk.daoHub.successExec", fallback: "Payment sent")
      /// The treasury payment is on its way to the recipient.
      public static let successExecBody = L10n.tr("Localizable", "nighthawk.daoHub.successExecBody", fallback: "The treasury payment is on its way to the recipient.")
      /// Funds added
      public static let successFund = L10n.tr("Localizable", "nighthawk.daoHub.successFund", fallback: "Funds added")
      /// The treasury shows them once the network confirms the transaction.
      public static let successFundBody = L10n.tr("Localizable", "nighthawk.daoHub.successFundBody", fallback: "The treasury shows them once the network confirms the transaction.")
      /// Proposal sent
      public static let successPropose = L10n.tr("Localizable", "nighthawk.daoHub.successPropose", fallback: "Proposal sent")
      /// Members can vote once the network confirms it.
      public static let successProposeBody = L10n.tr("Localizable", "nighthawk.daoHub.successProposeBody", fallback: "Members can vote once the network confirms it.")
      /// Vote cast
      public static let successVote = L10n.tr("Localizable", "nighthawk.daoHub.successVote", fallback: "Vote cast")
      /// Your vote counts privately once the network confirms it.
      public static let successVoteBody = L10n.tr("Localizable", "nighthawk.daoHub.successVoteBody", fallback: "Your vote counts privately once the network confirms it.")
      /// Supply frozen.
      public static let supplyFrozen = L10n.tr("Localizable", "nighthawk.daoHub.supplyFrozen", fallback: "Supply frozen.")
      /// Supply frozen
      public static let supplyFrozenShort = L10n.tr("Localizable", "nighthawk.daoHub.supplyFrozenShort", fallback: "Supply frozen")
      /// DAO
      public static let title = L10n.tr("Localizable", "nighthawk.daoHub.title", fallback: "DAO")
      /// To
      public static let to = L10n.tr("Localizable", "nighthawk.daoHub.to", fallback: "To")
      /// Token
      public static let token = L10n.tr("Localizable", "nighthawk.daoHub.token", fallback: "Token")
      /// Short name (up to 5 letters)
      public static let tokenAlias = L10n.tr("Localizable", "nighthawk.daoHub.tokenAlias", fallback: "Short name (up to 5 letters)")
      /// VOTE
      public static let tokenAliasPlaceholder = L10n.tr("Localizable", "nighthawk.daoHub.tokenAliasPlaceholder", fallback: "VOTE")
      /// Token ID
      public static let tokenIdPlaceholder = L10n.tr("Localizable", "nighthawk.daoHub.tokenIdPlaceholder", fallback: "Token ID")
      /// Tokens issued.
      public static let tokenIssued = L10n.tr("Localizable", "nighthawk.daoHub.tokenIssued", fallback: "Tokens issued.")
      /// %@ tokens
      public static func tokensAmount(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.tokensAmount", String(describing: p1), fallback: "%@ tokens")
      }
      /// to %@
      public static func toRecipient(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.toRecipient", String(describing: p1), fallback: "to %@")
      }
      /// Transaction
      public static let transaction = L10n.tr("Localizable", "nighthawk.daoHub.transaction", fallback: "Transaction")
      /// Treasury
      public static let treasury = L10n.tr("Localizable", "nighthawk.daoHub.treasury", fallback: "Treasury")
      /// The treasury is empty.
      public static let treasuryEmpty = L10n.tr("Localizable", "nighthawk.daoHub.treasuryEmpty", fallback: "The treasury is empty.")
      /// The treasury holds %@ %@.
      public static func treasuryHolds(_ p1: Any, _ p2: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.treasuryHolds", String(describing: p1), String(describing: p2), fallback: "The treasury holds %@ %@.")
      }
      /// This wallet has no key to see the treasury.
      public static let treasuryNoKey = L10n.tr("Localizable", "nighthawk.daoHub.treasuryNoKey", fallback: "This wallet has no key to see the treasury.")
      /// The treasury holds no %@ yet.
      public static func treasuryHoldsNone(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.treasuryHoldsNone", String(describing: p1), fallback: "The treasury holds no %@ yet.")
      }
      /// %@ treasury
      public static func treasuryOf(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.treasuryOf", String(describing: p1), fallback: "%@ treasury")
      }
      /// Try again
      public static let tryAgain = L10n.tr("Localizable", "nighthawk.daoHub.tryAgain", fallback: "Try again")
      /// Your vote counts with all your governance tokens. It is private and cannot be changed.
      public static let voteHint = L10n.tr("Localizable", "nighthawk.daoHub.voteHint", fallback: "Your vote counts with all your governance tokens. It is private and cannot be changed.")
      /// Vote no
      public static let voteNo = L10n.tr("Localizable", "nighthawk.daoHub.voteNo", fallback: "Vote no")
      /// No
      public static let voteNoLabel = L10n.tr("Localizable", "nighthawk.daoHub.voteNoLabel", fallback: "No")
      /// Your vote is private and final.
      public static let voteNote = L10n.tr("Localizable", "nighthawk.daoHub.voteNote", fallback: "Your vote is private and final.")
      /// %@%% yes, %@%% needed
      public static func voteShare(_ p1: Any, _ p2: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.voteShare", String(describing: p1), String(describing: p2), fallback: "%@%% yes, %@%% needed")
      }
      /// This wallet cannot read the votes.
      public static let votesHidden = L10n.tr("Localizable", "nighthawk.daoHub.votesHidden", fallback: "This wallet cannot read the votes.")
      /// Still needed for the quorum: %@
      public static func votesMissing(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.votesMissing", String(describing: p1), fallback: "Still needed for the quorum: %@")
      }
      /// Quorum
      public static let votesNeeded = L10n.tr("Localizable", "nighthawk.daoHub.votesNeeded", fallback: "Quorum")
      /// Governance tokens that must vote before a proposal can pass.
      public static let votesNeededHint = L10n.tr("Localizable", "nighthawk.daoHub.votesNeededHint", fallback: "Governance tokens that must vote before a proposal can pass.")
      /// Your vote is waiting for a block
      public static let voteWaiting = L10n.tr("Localizable", "nighthawk.daoHub.voteWaiting", fallback: "Your vote is waiting for a block")
      /// Vote weight
      public static let voteWeightTitle = L10n.tr("Localizable", "nighthawk.daoHub.voteWeightTitle", fallback: "Vote weight")
      /// All your %@
      public static func voteWeightValue(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.voteWeightValue", String(describing: p1), fallback: "All your %@")
      }
      /// Vote yes
      public static let voteYes = L10n.tr("Localizable", "nighthawk.daoHub.voteYes", fallback: "Vote yes")
      /// Yes
      public static let voteYesLabel = L10n.tr("Localizable", "nighthawk.daoHub.voteYesLabel", fallback: "Yes")
      /// Voting
      public static let voting = L10n.tr("Localizable", "nighthawk.daoHub.voting", fallback: "Voting")
      /// Voting closes at
      public static let votingCloses = L10n.tr("Localizable", "nighthawk.daoHub.votingCloses", fallback: "Voting closes at")
      /// Voting rules
      public static let votingRules = L10n.tr("Localizable", "nighthawk.daoHub.votingRules", fallback: "Voting rules")
      /// Voting time
      public static let votingTime = L10n.tr("Localizable", "nighthawk.daoHub.votingTime", fallback: "Voting time")
      /// Wallet is not ready yet. Finish setup or wait for the wallet to initialize.
      public static let walletNotReady = L10n.tr("Localizable", "nighthawk.daoHub.walletNotReady", fallback: "Wallet is not ready yet. Finish setup or wait for the wallet to initialize.")
      /// Wallet sync is stopped. Resume sync from the Wallet tab, then open DAO Hub again.
      public static let walletStopped = L10n.tr("Localizable", "nighthawk.daoHub.walletStopped", fallback: "Wallet sync is stopped. Resume sync from the Wallet tab, then open DAO Hub again.")
      /// Wallet sync failed: %@
      public static func walletSyncFailed(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.walletSyncFailed", String(describing: p1), fallback: "Wallet sync failed: %@")
      }
      /// Wallet sync is still in progress. Open DAO Hub again once your wallet is up to date.
      public static let walletSyncing = L10n.tr("Localizable", "nighthawk.daoHub.walletSyncing", fallback: "Wallet sync is still in progress. Open DAO Hub again once your wallet is up to date.")
      /// Who gets paid?
      public static let whoGetsPaid = L10n.tr("Localizable", "nighthawk.daoHub.whoGetsPaid", fallback: "Who gets paid?")
      /// Working…
      public static let working = L10n.tr("Localizable", "nighthawk.daoHub.working", fallback: "Working…")
      /// Yes share (%%)
      public static let yesShare = L10n.tr("Localizable", "nighthawk.daoHub.yesShare", fallback: "Yes share (%%)")
      /// Share of votes that must be yes, from 1 to 100.
      public static let yesShareHint = L10n.tr("Localizable", "nighthawk.daoHub.yesShareHint", fallback: "Share of votes that must be yes, from 1 to 100.")
      /// You can %@
      public static func youCan(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.youCan", String(describing: p1), fallback: "You can %@")
      }
      /// You can issue more
      public static let youCanIssue = L10n.tr("Localizable", "nighthawk.daoHub.youCanIssue", fallback: "You can issue more")
      /// You have %@ %@.
      public static func youHave(_ p1: Any, _ p2: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.daoHub.youHave", String(describing: p1), String(describing: p2), fallback: "You have %@ %@.")
      }
      /// You voted no
      public static let youVotedNo = L10n.tr("Localizable", "nighthawk.daoHub.youVotedNo", fallback: "You voted no")
      /// You voted yes
      public static let youVotedYes = L10n.tr("Localizable", "nighthawk.daoHub.youVotedYes", fallback: "You voted yes")
    }
    public enum Dex {
      /// Coming soon
      public static let comingSoon = L10n.tr("Localizable", "nighthawk.dex.comingSoon", fallback: "Coming soon")
      /// The DarkFi DEX will live here. Send, receive, and request stay on Wallet.
      public static let comingSoonBody = L10n.tr("Localizable", "nighthawk.dex.comingSoonBody", fallback: "The DarkFi DEX will live here. Send, receive, and request stay on Wallet.")
      /// DEX
      public static let title = L10n.tr("Localizable", "nighthawk.dex.title", fallback: "DEX")
    }
    public enum ExportSeed {
      /// Export the seed words to a password protected PDF which can be backed up to user secured portable storage devices.
      public static let description = L10n.tr("Localizable", "nighthawk.exportSeed.description", fallback: "Export the seed words to a password protected PDF which can be backed up to user secured portable storage devices.")
      /// Export PDF
      public static let export = L10n.tr("Localizable", "nighthawk.exportSeed.export", fallback: "Export PDF")
      /// Please Enter Password
      public static let passwordPlaceholder = L10n.tr("Localizable", "nighthawk.exportSeed.passwordPlaceholder", fallback: "Please Enter Password")
      /// Export as PDF
      public static let title = L10n.tr("Localizable", "nighthawk.exportSeed.title", fallback: "Export as PDF")
    }
    public enum FlowSync {
      /// Sync activity over the last minute: network download above the line, decryption and Merkle work below it, newest on the right.
      public static let description = L10n.tr("Localizable", "nighthawk.flowSync.description", fallback: "Sync activity over the last minute: network download above the line, decryption and Merkle work below it, newest on the right.")
      /// ⚙ %@ notes/s
      public static func notesRate(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.flowSync.notesRate", String(describing: p1), fallback: "⚙ %@ notes/s")
      }
      /// now
      public static let now = L10n.tr("Localizable", "nighthawk.flowSync.now", fallback: "now")
    }
    public enum HomeScreen {
      /// Chat
      public static let chat = L10n.tr("Localizable", "nighthawk.homeScreen.chat", fallback: "Chat")
      /// DEX
      public static let dex = L10n.tr("Localizable", "nighthawk.homeScreen.dex", fallback: "DEX")
      /// Expecting %@ %@
      public static func expectingFunds(_ p1: Any, _ p2: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.homeScreen.expectingFunds", String(describing: p1), String(describing: p2), fallback: "Expecting %@ %@")
      }
      /// Settings
      public static let settings = L10n.tr("Localizable", "nighthawk.homeScreen.settings", fallback: "Settings")
      /// Wallet
      public static let wallet = L10n.tr("Localizable", "nighthawk.homeScreen.wallet", fallback: "Wallet")
    }
    public enum ImportWallet {
      /// Birthday Height (optional)
      public static let birthdayHeight = L10n.tr("Localizable", "nighthawk.importWallet.birthdayHeight", fallback: "Birthday Height (optional)")
      /// Continue
      public static let `continue` = L10n.tr("Localizable", "nighthawk.importWallet.continue", fallback: "Continue")
      /// Enter your 22 word seed phrase below. If you do not have this phrase, you will need to create a new wallet.
      public static let enterSeedPhrase = L10n.tr("Localizable", "nighthawk.importWallet.enterSeedPhrase", fallback: "Enter your 22 word seed phrase below. If you do not have this phrase, you will need to create a new wallet.")
      /// Error ⸱ This doesn't look like a valid birthday height
      public static let invalidBirthday = L10n.tr("Localizable", "nighthawk.importWallet.invalidBirthday", fallback: "Error ⸱ This doesn't look like a valid birthday height")
      /// Error ⸱ This doesn't look like a valid seed phrase
      public static let invalidMnemonic = L10n.tr("Localizable", "nighthawk.importWallet.invalidMnemonic", fallback: "Error ⸱ This doesn't look like a valid seed phrase")
      /// Restore from backup
      public static let restoreFromBackup = L10n.tr("Localizable", "nighthawk.importWallet.restoreFromBackup", fallback: "Restore from backup")
      /// Your seed phrase
      public static let yourSeedPhrase = L10n.tr("Localizable", "nighthawk.importWallet.yourSeedPhrase", fallback: "Your seed phrase")
      public enum Alert {
        public enum Failed {
          /// Error: %@ (code: %@)
          public static func message(_ p1: Any, _ p2: Any) -> String {
            return L10n.tr("Localizable", "nighthawk.importWallet.alert.failed.message", String(describing: p1), String(describing: p2), fallback: "Error: %@ (code: %@)")
          }
          /// Failed to restore wallet
          public static let title = L10n.tr("Localizable", "nighthawk.importWallet.alert.failed.title", fallback: "Failed to restore wallet")
        }
      }
    }
    public enum ImportWalletSuccess {
      /// Success
      public static let success = L10n.tr("Localizable", "nighthawk.importWalletSuccess.success", fallback: "Success")
      /// View wallet
      public static let viewWallet = L10n.tr("Localizable", "nighthawk.importWalletSuccess.viewWallet", fallback: "View wallet")
    }
    public enum ImportWarning {
      /// Please only import a seed phrase that was initially generated by Nighthawk. Other wallets operate differently, which may lead to inaccurate reporting of funds for your transactions.
      public static let description = L10n.tr("Localizable", "nighthawk.importWarning.description", fallback: "Please only import a seed phrase that was initially generated by Nighthawk. Other wallets operate differently, which may lead to inaccurate reporting of funds for your transactions.")
      /// Proceed
      public static let proceed = L10n.tr("Localizable", "nighthawk.importWarning.proceed", fallback: "Proceed")
      /// Before you continue
      public static let title = L10n.tr("Localizable", "nighthawk.importWarning.title", fallback: "Before you continue")
    }
    public enum LocalAuthentication {
      /// You must authenticate to access your Nighthawk wallet.
      public static let accessWalletReason = L10n.tr("Localizable", "nighthawk.localAuthentication.accessWalletReason", fallback: "You must authenticate to access your Nighthawk wallet.")
      /// You must authenticate to send funds from your wallet.
      public static let sendFundsReason = L10n.tr("Localizable", "nighthawk.localAuthentication.sendFundsReason", fallback: "You must authenticate to send funds from your wallet.")
    }
    public enum Notifications {
      /// New private message
      public static let newPrivateMessage = L10n.tr("Localizable", "nighthawk.notifications.newPrivateMessage", fallback: "New private message")
      /// Nighthawk
      public static let title = L10n.tr("Localizable", "nighthawk.notifications.title", fallback: "Nighthawk")
    }
    public enum Receive {
      /// Copy DarkFi address
      public static let copyAddress = L10n.tr("Localizable", "nighthawk.receive.copyAddress", fallback: "Copy DarkFi address")
      /// Your wallet address will be copied to the clipboard.
      public static let copyAddressDetail = L10n.tr("Localizable", "nighthawk.receive.copyAddressDetail", fallback: "Your wallet address will be copied to the clipboard.")
      /// Failed to generate address
      public static let generateFailed = L10n.tr("Localizable", "nighthawk.receive.generateFailed", fallback: "Failed to generate address")
      /// New Address
      public static let generateNewAddress = L10n.tr("Localizable", "nighthawk.receive.generateNewAddress", fallback: "New Address")
      /// Derive a fresh receive address for this wallet.
      public static let generateNewAddressDetail = L10n.tr("Localizable", "nighthawk.receive.generateNewAddressDetail", fallback: "Derive a fresh receive address for this wallet.")
      /// Restore can recover 5 extra receive addresses. Reusing an address from that window.
      public static let lookaheadLimitReached = L10n.tr("Localizable", "nighthawk.receive.lookaheadLimitReached", fallback: "Restore can recover 5 extra receive addresses. Reusing an address from that window.")
      /// New address generated
      public static let newAddressGenerated = L10n.tr("Localizable", "nighthawk.receive.newAddressGenerated", fallback: "New address generated")
      /// Receive money privately
      public static let receivePrivately = L10n.tr("Localizable", "nighthawk.receive.receivePrivately", fallback: "Receive money privately")
      /// Send and receive DRK
      public static let sendAndReceive = L10n.tr("Localizable", "nighthawk.receive.sendAndReceive", fallback: "Send and receive DRK")
      /// Show QR Code
      public static let showQr = L10n.tr("Localizable", "nighthawk.receive.showQr", fallback: "Show QR Code")
      /// Let someone scan to send you money.
      public static let showQrDetail = L10n.tr("Localizable", "nighthawk.receive.showQrDetail", fallback: "Let someone scan to send you money.")
    }
    public enum RecoveryPhraseDisplay {
      /// I confirm I have saved my seed phrase.
      public static let confirmPhraseWrittenDownCheckBox = L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.confirmPhraseWrittenDownCheckBox", fallback: "I confirm I have saved my seed phrase.")
      /// Check the box to confirm you saved the seed phrase.
      public static let confirmSavedHint = L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.confirmSavedHint", fallback: "Check the box to confirm you saved the seed phrase.")
      /// Continue
      public static let `continue` = L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.continue", fallback: "Continue")
      /// Export as PDF
      public static let exportAsPdf = L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.exportAsPdf", fallback: "Export as PDF")
      /// The first launch can take a few minutes while the network starts.
      public static let firstLaunchSlow = L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.firstLaunchSlow", fallback: "The first launch can take a few minutes while the network starts.")
      /// If you lose access to your phone or Nighthawk wallet, the only way you can regain access to your DarkFi is if you have this 22 word phrase and wallet birthday code.
      public static let instructions1 = L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.instructions1", fallback: "If you lose access to your phone or Nighthawk wallet, the only way you can regain access to your DarkFi is if you have this 22 word phrase and wallet birthday code.")
      /// Write it down on paper and store it somewhere safe.
      public static let instructions2 = L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.instructions2", fallback: "Write it down on paper and store it somewhere safe.")
      /// The recovery phrase could not be read. Close the app and open it again.
      public static let notReadable = L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.notReadable", fallback: "The recovery phrase could not be read. Close the app and open it again.")
      /// Opening wallet…
      public static let openingWallet = L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.openingWallet", fallback: "Opening wallet…")
      /// These are seed words used to restore your DarkFi in Nighthawk Wallet:
      public static let pdfHeader = L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.pdfHeader", fallback: "These are seed words used to restore your DarkFi in Nighthawk Wallet:")
      /// Backup PDF generated at %@
      public static func pdfTimestamp(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.pdfTimestamp", String(describing: p1), fallback: "Backup PDF generated at %@")
      }
      /// Enter the requested words from your recovery phrase to confirm you wrote it down.
      public static let quizSubtitle = L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.quizSubtitle", fallback: "Enter the requested words from your recovery phrase to confirm you wrote it down.")
      /// Confirm Backup (3 Words)
      public static let quizTitle = L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.quizTitle", fallback: "Confirm Backup (3 Words)")
      /// Screen recording or screenshot detected.
      /// Seed phrase hidden for security.
      public static let screenCaptured = L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.screenCaptured", fallback: "Screen recording or screenshot detected.\nSeed phrase hidden for security.")
      /// Write down your backup seed
      public static let title = L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.title", fallback: "Write down your backup seed")
      /// Word #%@ does not match
      public static func wordMismatch(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.wordMismatch", String(describing: p1), fallback: "Word #%@ does not match")
      }
      /// Word #%@
      public static func wordPlaceholder(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.recoveryPhraseDisplay.wordPlaceholder", String(describing: p1), fallback: "Word #%@")
      }
    }
    public enum RequestMoney {
      /// Amount
      public static let amount = L10n.tr("Localizable", "nighthawk.requestMoney.amount", fallback: "Amount")
      /// Copied
      public static let copied = L10n.tr("Localizable", "nighthawk.requestMoney.copied", fallback: "Copied")
      /// Copy invoice
      public static let copyInvoice = L10n.tr("Localizable", "nighthawk.requestMoney.copyInvoice", fallback: "Copy invoice")
      /// Memo
      public static let memo = L10n.tr("Localizable", "nighthawk.requestMoney.memo", fallback: "Memo")
      /// One receive address. The QR is a drk: invoice with the amount and memo you enter.
      public static let subtitle = L10n.tr("Localizable", "nighthawk.requestMoney.subtitle", fallback: "One receive address. The QR is a drk: invoice with the amount and memo you enter.")
      /// Request money
      public static let title = L10n.tr("Localizable", "nighthawk.requestMoney.title", fallback: "Request money")
    }
    public enum Seed {
      /// Wallet height
      public static let walletHeight = L10n.tr("Localizable", "nighthawk.seed.walletHeight", fallback: "Wallet height")
    }
    public enum SettingsTab {
      /// Nighthawk v%@ & Licenses
      public static func aboutSubtitle(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.settingsTab.aboutSubtitle", String(describing: p1), fallback: "Nighthawk v%@ & Licenses")
      }
      /// About
      public static let aboutTitle = L10n.tr("Localizable", "nighthawk.settingsTab.aboutTitle", fallback: "About")
      /// Less common settings
      public static let advancedSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.advancedSubtitle", fallback: "Less common settings")
      /// Advanced
      public static let advancedTitle = L10n.tr("Localizable", "nighthawk.settingsTab.advancedTitle", fallback: "Advanced")
      /// Keep your wallet safe in case you lose your phone
      public static let backupSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.backupSubtitle", fallback: "Keep your wallet safe in case you lose your phone")
      /// Backup your wallet
      public static let backupTitle = L10n.tr("Localizable", "nighthawk.settingsTab.backupTitle", fallback: "Backup your wallet")
      /// Nighthawk ID, encryption, and connection
      public static let chatSettingsSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettingsSubtitle", fallback: "Nighthawk ID, encryption, and connection")
      /// Chat Settings
      public static let chatSettingsTitle = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettingsTitle", fallback: "Chat Settings")
      /// Theme and fiat currency
      public static let displaySubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.displaySubtitle", fallback: "Theme and fiat currency")
      /// Display
      public static let displayTitle = L10n.tr("Localizable", "nighthawk.settingsTab.displayTitle", fallback: "Display")
      /// Fiat Currency
      public static let fiatTitle = L10n.tr("Localizable", "nighthawk.settingsTab.fiatTitle", fallback: "Fiat Currency")
      /// Sync server, call relay, and the Nym or Tor network. Nym by default.
      public static let networkPrivacySubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.networkPrivacySubtitle", fallback: "Sync server, call relay, and the Nym or Tor network. Nym by default.")
      /// Network
      public static let networkPrivacyTitle = L10n.tr("Localizable", "nighthawk.settingsTab.networkPrivacyTitle", fallback: "Network")
      /// Reminding you to keep the wallet up-to-date
      public static let notificationsSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.notificationsSubtitle", fallback: "Reminding you to keep the wallet up-to-date")
      /// Sync notifications
      public static let notificationsTitle = L10n.tr("Localizable", "nighthawk.settingsTab.notificationsTitle", fallback: "Sync notifications")
      /// Rescan wallet balances to troubleshoot issues
      public static let rescanSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.rescanSubtitle", fallback: "Rescan wallet balances to troubleshoot issues")
      /// Rescan wallet
      public static let rescanTitle = L10n.tr("Localizable", "nighthawk.settingsTab.rescanTitle", fallback: "Rescan wallet")
      /// %@ & 6-digit PIN
      public static func securityBiometricsAndPin(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.settingsTab.securityBiometricsAndPin", String(describing: p1), fallback: "%@ & 6-digit PIN")
      }
      /// 6-digit App PIN
      public static let securityPinOnly = L10n.tr("Localizable", "nighthawk.settingsTab.securityPinOnly", fallback: "6-digit App PIN")
      /// Security
      public static let securityTitle = L10n.tr("Localizable", "nighthawk.settingsTab.securityTitle", fallback: "Security")
      /// Select a setting on the left to open it.
      public static let selectSettingPrompt = L10n.tr("Localizable", "nighthawk.settingsTab.selectSettingPrompt", fallback: "Select a setting on the left to open it.")
      /// Settings
      public static let settings = L10n.tr("Localizable", "nighthawk.settingsTab.settings", fallback: "Settings")
      /// Private DarkFi wallet & encrypted DarkIRC chat — Nighthawk Wallet
      public static let shareMessage = L10n.tr("Localizable", "nighthawk.settingsTab.shareMessage", fallback: "Private DarkFi wallet & encrypted DarkIRC chat — Nighthawk Wallet")
      /// Nighthawk Wallet
      public static let shareSubject = L10n.tr("Localizable", "nighthawk.settingsTab.shareSubject", fallback: "Nighthawk Wallet")
      /// Invite friends to Nighthawk Wallet
      public static let shareSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.shareSubtitle", fallback: "Invite friends to Nighthawk Wallet")
      /// Share Nighthawk
      public static let shareTitle = L10n.tr("Localizable", "nighthawk.settingsTab.shareTitle", fallback: "Share Nighthawk")
      public enum Advanced {
        public enum AppIcon {
          /// Default
          public static let `default` = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.appIcon.default", fallback: "Default")
          /// Retro
          public static let retro = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.appIcon.retro", fallback: "Retro")
          /// App icon
          public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.appIcon.title", fallback: "App icon")
        }
        public enum DeleteWallet {
          /// CAUTION: Completely nukes this wallet — seed words, SQLCipher pass, and on-device databases. You cannot recover funds without your seed. Close and relaunch the app before creating or restoring a wallet.
          public static let subtitle = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.deleteWallet.subtitle", fallback: "CAUTION: Completely nukes this wallet — seed words, SQLCipher pass, and on-device databases. You cannot recover funds without your seed. Close and relaunch the app before creating or restoring a wallet.")
          /// Nuke wallet
          public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.deleteWallet.title", fallback: "Nuke wallet")
          public enum Alert {
            public enum LastWarning {
              /// This operation is IRREVERSIBLE. Restoring your funds will be impossible without your seed words. Be ABSOLUTELY sure you have them saved somewhere safe before proceeding. Do you still want to proceed?
              public static let message = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.deleteWallet.alert.lastWarning.message", fallback: "This operation is IRREVERSIBLE. Restoring your funds will be impossible without your seed words. Be ABSOLUTELY sure you have them saved somewhere safe before proceeding. Do you still want to proceed?")
              /// ARE YOU SURE?
              public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.deleteWallet.alert.lastWarning.title", fallback: "ARE YOU SURE?")
            }
            public enum RelaunchRequired {
              /// I confirm, nuke wallet
              public static let confirm = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.deleteWallet.alert.relaunchRequired.confirm", fallback: "I confirm, nuke wallet")
              /// Nuking the wallet is an extremely sensitive operation. So sensitive, in fact, that you must manually close the app and restart Nighthawk before creating a new wallet or restoring a wallet.
              public static let message = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.deleteWallet.alert.relaunchRequired.message", fallback: "Nuking the wallet is an extremely sensitive operation. So sensitive, in fact, that you must manually close the app and restart Nighthawk before creating a new wallet or restoring a wallet.")
              /// FINAL WARNING
              public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.deleteWallet.alert.relaunchRequired.title", fallback: "FINAL WARNING")
            }
          }
        }
        public enum DisableDirect {
          /// Disable Direct
          public static let confirm = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.disableDirect.confirm", fallback: "Disable Direct")
          /// Permanently block Direct (clearnet) fallback and "Continue without Nym" across wallet and chat.
          public static let detail = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.disableDirect.detail", fallback: "Permanently block Direct (clearnet) fallback and \"Continue without Nym\" across wallet and chat.")
          /// Permanently block Direct (clearnet) fallback and "Continue without Nym" across wallet and chat. All traffic will require Nym or Tor.
          public static let message = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.disableDirect.message", fallback: "Permanently block Direct (clearnet) fallback and \"Continue without Nym\" across wallet and chat. All traffic will require Nym or Tor.")
          /// Disable direct connections
          public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.disableDirect.title", fallback: "Disable direct connections")
        }
        public enum Mesh {
          /// Relay DarkIRC with nearby Nighthawk phones over Bluetooth. Share-internet stays off.
          public static let subtitle = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.mesh.subtitle", fallback: "Relay DarkIRC with nearby Nighthawk phones over Bluetooth. Share-internet stays off.")
          /// Nearby mesh
          public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.mesh.title", fallback: "Nearby mesh")
        }
        public enum NukeLocalDatabases {
          /// Removes the on-device wallet DB and sync cache only. Your seed words stay in Keychain so you can reopen and rescan. Use this after a native upgrade that cannot open an older database.
          public static let subtitle = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.nukeLocalDatabases.subtitle", fallback: "Removes the on-device wallet DB and sync cache only. Your seed words stay in Keychain so you can reopen and rescan. Use this after a native upgrade that cannot open an older database.")
          /// Delete local databases
          public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.nukeLocalDatabases.title", fallback: "Delete local databases")
          public enum Alert {
            /// Delete databases
            public static let confirm = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.nukeLocalDatabases.alert.confirm", fallback: "Delete databases")
            /// This deletes darkfi_wallet.db and darkfi_cache on this device. Your recovery phrase is kept. The wallet will reopen and rescan from the network.
            public static let message = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.nukeLocalDatabases.alert.message", fallback: "This deletes darkfi_wallet.db and darkfi_cache on this device. Your recovery phrase is kept. The wallet will reopen and rescan from the network.")
            /// Delete local databases?
            public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.nukeLocalDatabases.alert.title", fallback: "Delete local databases?")
            public enum Failed {
              /// Could not delete local databases
              public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.nukeLocalDatabases.alert.failed.title", fallback: "Could not delete local databases")
            }
            public enum Success {
              /// Wallet data was removed. Reopening from your seed and starting a fresh scan.
              public static let message = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.nukeLocalDatabases.alert.success.message", fallback: "Wallet data was removed. Reopening from your seed and starting a fresh scan.")
              /// Local databases cleared
              public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.nukeLocalDatabases.alert.success.title", fallback: "Local databases cleared")
            }
          }
        }
        public enum ScreenMode {
          /// Keep on
          public static let keepOn = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.screenMode.keepOn", fallback: "Keep on")
          /// Off
          public static let off = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.screenMode.off", fallback: "Off")
          /// If you haven't opened your wallet in a while, the sync process can take some time. Setting screen mode to 'Keep on' will ensure your phone doesn't fall asleep while syncing.
          public static let subtitle = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.screenMode.subtitle", fallback: "If you haven't opened your wallet in a while, the sync process can take some time. Setting screen mode to 'Keep on' will ensure your phone doesn't fall asleep while syncing.")
          /// Keep screen on
          public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.screenMode.title", fallback: "Keep screen on")
        }
        public enum Sounds {
          /// Play a short sound for a new chat, a connection, a sent transaction, and a received payment.
          public static let subtitle = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.sounds.subtitle", fallback: "Play a short sound for a new chat, a connection, a sent transaction, and a received payment.")
          /// Sounds
          public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.sounds.title", fallback: "Sounds")
        }
        public enum UnifOmr {
          /// Off (default): padded trial decryption finds every payment, including sends from drk or another server. On: UnifOMR v4, built for busy chains. Uploads ~31.1 MiB of session keys daily over Nym or Tor, so quiet chains cost more total traffic than normal sync. Returns up to 20 matches per window and pauses visibly if more arrive. The directory holds up to 512 entries (temporary limit); chat contacts can share keys directly. DarkFi payments are not post-quantum.
          public static let subtitle = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.unifOmr.subtitle", fallback: "Off (default): padded trial decryption finds every payment, including sends from drk or another server. On: UnifOMR v4, built for busy chains. Uploads ~31.1 MiB of session keys daily over Nym or Tor, so quiet chains cost more total traffic than normal sync. Returns up to 20 matches per window and pauses visibly if more arrive. The directory holds up to 512 entries (temporary limit); chat contacts can share keys directly. DarkFi payments are not post-quantum.")
          /// UnifOMR v4 (opt-in)
          public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.advanced.unifOmr.title", fallback: "UnifOMR v4 (opt-in)")
        }
      }
      public enum Alert {
        public enum Rescan {
          /// Rescanning may take up to 10 hours depending on the length of history of your wallet's transactions. Would you like to start a rescan?
          public static let message = L10n.tr("Localizable", "nighthawk.settingsTab.alert.rescan.message", fallback: "Rescanning may take up to 10 hours depending on the length of history of your wallet's transactions. Would you like to start a rescan?")
          /// Rescan this wallet?
          public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.alert.rescan.title", fallback: "Rescan this wallet?")
          public enum CantStartSync {
            /// Error: %@ (code: %@)
            public static func message(_ p1: Any, _ p2: Any) -> String {
              return L10n.tr("Localizable", "nighthawk.settingsTab.alert.rescan.cantStartSync.message", String(describing: p1), String(describing: p2), fallback: "Error: %@ (code: %@)")
            }
            /// Can't start sync process after rewind
            public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.alert.rescan.cantStartSync.title", fallback: "Can't start sync process after rewind")
          }
          public enum Failed {
            /// Error: %@ (code: %@)
            public static func message(_ p1: Any, _ p2: Any) -> String {
              return L10n.tr("Localizable", "nighthawk.settingsTab.alert.rescan.failed.message", String(describing: p1), String(describing: p2), fallback: "Error: %@ (code: %@)")
            }
            /// Rescan failed
            public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.alert.rescan.failed.title", fallback: "Rescan failed")
          }
        }
      }
      public enum Backup {
        /// View seed
        public static let viewSeedWarningAlertConfirmAction = L10n.tr("Localizable", "nighthawk.settingsTab.backup.viewSeedWarningAlertConfirmAction", fallback: "View seed")
        /// WARNING: Please make sure that you are the only one viewing your phone as your wallet seed key will be shown in the next screen.
        public static let viewSeedWarningAlertMessage = L10n.tr("Localizable", "nighthawk.settingsTab.backup.viewSeedWarningAlertMessage", fallback: "WARNING: Please make sure that you are the only one viewing your phone as your wallet seed key will be shown in the next screen.")
        /// View seed words?
        public static let viewSeedWarningAlertTitle = L10n.tr("Localizable", "nighthawk.settingsTab.backup.viewSeedWarningAlertTitle", fallback: "View seed words?")
      }
      public enum ChangeServer {
        /// Custom
        public static let custom = L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.custom", fallback: "Custom")
        /// Default (%@)
        public static func `default`(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.default", String(describing: p1), fallback: "Default (%@)")
        }
        /// Custom servers are not operated by Nighthawk. We recommend using Nym for enhanced privacy when making transactions.
        public static let disclaimer = L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.disclaimer", fallback: "Custom servers are not operated by Nighthawk. We recommend using Nym for enhanced privacy when making transactions.")
        /// https://host:443 or 127.0.0.1:9067
        public static let placeholder = L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.placeholder", fallback: "https://host:443 or 127.0.0.1:9067")
        /// The port you entered is not a standard DarkFi lightwallet port (9067 or 443 for TLS). Using a non-standard port may prevent sync.
        public static let portWarningMessage = L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.portWarningMessage", fallback: "The port you entered is not a standard DarkFi lightwallet port (9067 or 443 for TLS). Using a non-standard port may prevent sync.")
        /// Non-Standard Port
        public static let portWarningTitle = L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.portWarningTitle", fallback: "Non-Standard Port")
        /// Use Anyway
        public static let portWarningUseAnyway = L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.portWarningUseAnyway", fallback: "Use Anyway")
        /// Local Lightwalletd
        public static let presetLocal = L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.presetLocal", fallback: "Local Lightwalletd")
        /// Presets
        public static let presets = L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.presets", fallback: "Presets")
        /// Nighthawk Testnet (HTTPS)
        public static let presetTestnet = L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.presetTestnet", fallback: "Nighthawk Testnet (HTTPS)")
        /// Save
        public static let save = L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.save", fallback: "Save")
        /// Required for remote servers; pinned by SHA-256 certificate digest.
        public static let useTlsSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.useTlsSubtitle", fallback: "Required for remote servers; pinned by SHA-256 certificate digest.")
        /// Use TLS (HTTPS)
        public static let useTlsTitle = L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.useTlsTitle", fallback: "Use TLS (HTTPS)")
        public enum Alert {
          public enum ChangeServerFailed {
            /// Error: %@ (code: %@)
            public static func message(_ p1: Any, _ p2: Any) -> String {
              return L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.alert.changeServerFailed.message", String(describing: p1), String(describing: p2), fallback: "Error: %@ (code: %@)")
            }
            /// Unable to change server
            public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.alert.changeServerFailed.title", fallback: "Unable to change server")
          }
        }
        public enum Custom {
          /// Error ⸱ This doesn't look like a valid server address
          public static let invalidLightwalletd = L10n.tr("Localizable", "nighthawk.settingsTab.changeServer.custom.invalidLightwalletd", fallback: "Error ⸱ This doesn't look like a valid server address")
        }
      }
      public enum ChatSettings {
        /// Add encrypted contact
        public static let addContact = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.addContact", fallback: "Add encrypted contact")
        /// Add contact
        public static let addContactButton = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.addContactButton", fallback: "Add contact")
        /// Add Encrypted Contact
        public static let addContactSheetTitle = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.addContactSheetTitle", fallback: "Add Encrypted Contact")
        /// A tap queues the offer on this phone. It is sent only over Nym, Tor, or nearby mesh, and the file is not downloaded automatically.
        public static let allowFudSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.allowFudSubtitle", fallback: "A tap queues the offer on this phone. It is sent only over Nym, Tor, or nearby mesh, and the file is not downloaded automatically.")
        /// Allow fud:// file offers
        public static let allowFudTitle = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.allowFudTitle", fallback: "Allow fud:// file offers")
        /// Apply & reconnect
        public static let applyReconnect = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.applyReconnect", fallback: "Apply & reconnect")
        /// Public #channels are plaintext on DarkIRC. Only 1:1 DMs use ChaChaBox end-to-end encryption. Group/channel E2E is not available yet.
        public static let channelPrivacyBody = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.channelPrivacyBody", fallback: "Public #channels are plaintext on DarkIRC. Only 1:1 DMs use ChaChaBox end-to-end encryption. Group/channel E2E is not available yet.")
        /// CHANNEL PRIVACY
        public static let channelPrivacySection = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.channelPrivacySection", fallback: "CHANNEL PRIVACY")
        /// Copy contact invite URI
        public static let copyInviteUri = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.copyInviteUri", fallback: "Copy contact invite URI")
        /// More hours show older messages but take longer to load. The default is 8.
        public static let dagHistorySubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.dagHistorySubtitle", fallback: "More hours show older messages but take longer to load. The default is 8.")
        /// Channel history to load, in hours (1–24)
        public static let dagHistoryTitle = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.dagHistoryTitle", fallback: "Channel history to load, in hours (1–24)")
        /// EMBEDDED NODE SYNC
        public static let embeddedNodeSection = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.embeddedNodeSection", fallback: "EMBEDDED NODE SYNC")
        /// ENCRYPTED CONTACTS (DM)
        public static let encryptedContactsSection = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.encryptedContactsSection", fallback: "ENCRYPTED CONTACTS (DM)")
        /// Provide valid 32-byte Base58 DM keys.
        public static let errorInvalidDmKeys = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.errorInvalidDmKeys", fallback: "Provide valid 32-byte Base58 DM keys.")
        /// Unrecognized contact. Paste a signed nighthawk://card link or a 32-byte Base58 DM public key.
        public static let errorInvalidInvite = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.errorInvalidInvite", fallback: "Unrecognized contact. Paste a signed nighthawk://card link or a 32-byte Base58 DM public key.")
        /// Enter a valid contact nickname (cannot start with #).
        public static let errorInvalidNick = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.errorInvalidNick", fallback: "Enter a valid contact nickname (cannot start with #).")
        /// Could not rotate your DM keys. This device has no Nighthawk ID to derive them from.
        public static let errorKeyRotation = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.errorKeyRotation", fallback: "Could not rotate your DM keys. This device has no Nighthawk ID to derive them from.")
        /// Enter DM keys or a DarkFi wallet address.
        public static let errorMissingContactData = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.errorMissingContactData", fallback: "Enter DM keys or a DarkFi wallet address.")
        /// Connects faster and loads less history.
        public static let fastSyncSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.fastSyncSubtitle", fallback: "Connects faster and loads less history.")
        /// Fast sync (header-only)
        public static let fastSyncTitle = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.fastSyncTitle", fallback: "Fast sync (header-only)")
        /// FILE OFFERS
        public static let fileOffersSection = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.fileOffersSection", fallback: "FILE OFFERS")
        /// Fill
        public static let fill = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.fill", fallback: "Fill")
        /// Generate my DM keys
        public static let generateDmKeys = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.generateDmKeys", fallback: "Generate my DM keys")
        /// Generate my DM keypair
        public static let generateKeypair = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.generateKeypair", fallback: "Generate my DM keypair")
        /// Hide DM secret
        public static let hideDmSecret = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.hideDmSecret", fallback: "Hide DM secret")
        /// Contact card QR
        public static let inviteQrTitle = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.inviteQrTitle", fallback: "Contact card QR")
        /// My DM secret key (Base58)
        public static let myDmSecretPlaceholder = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.myDmSecretPlaceholder", fallback: "My DM secret key (Base58)")
        /// My public key: %@
        public static func myPublicKeyValue(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.myPublicKeyValue", String(describing: p1), fallback: "My public key: %@")
        }
        /// Nickname
        public static let nickname = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.nickname", fallback: "Nickname")
        /// No encrypted contacts configured.
        public static let noContacts = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.noContacts", fallback: "No encrypted contacts configured.")
        /// Paste a nighthawk://card link or DM public key
        public static let pasteInvitePlaceholder = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.pasteInvitePlaceholder", fallback: "Paste a nighthawk://card link or DM public key")
        /// Peer DM public key (Base58)
        public static let peerDmPubkeyPlaceholder = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.peerDmPubkeyPlaceholder", fallback: "Peer DM public key (Base58)")
        /// Remove
        public static let remove = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.remove", fallback: "Remove")
        /// Reveal DM secret
        public static let revealDmSecret = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.revealDmSecret", fallback: "Reveal DM secret")
        /// Safety number
        public static let safetyNumber = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.safetyNumber", fallback: "Safety number")
        /// Run darkirc inside the app
        public static let useEmbeddedSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.useEmbeddedSubtitle", fallback: "Run darkirc inside the app")
        /// Use embedded darkirc
        public static let useEmbeddedTitle = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.useEmbeddedTitle", fallback: "Use embedded darkirc")
        /// DarkFi wallet address (optional)
        public static let walletAddressOptional = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.walletAddressOptional", fallback: "DarkFi wallet address (optional)")
        /// Your public key (share with contact):
        public static let yourPublicKey = L10n.tr("Localizable", "nighthawk.settingsTab.chatSettings.yourPublicKey", fallback: "Your public key (share with contact):")
      }
      public enum Display {
        public enum Appearance {
          /// Dark
          public static let dark = L10n.tr("Localizable", "nighthawk.settingsTab.display.appearance.dark", fallback: "Stealth")
          /// Light
          public static let light = L10n.tr("Localizable", "nighthawk.settingsTab.display.appearance.light", fallback: "Light")
          /// System
          public static let system = L10n.tr("Localizable", "nighthawk.settingsTab.display.appearance.system", fallback: "System")
          /// Appearance
          public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.display.appearance.title", fallback: "Appearance")
        }
        public enum DefaultHomeTab {
          /// Chat
          public static let chat = L10n.tr("Localizable", "nighthawk.settingsTab.display.defaultHomeTab.chat", fallback: "Chat")
          /// Start tab
          public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.display.defaultHomeTab.title", fallback: "Start tab")
          /// Wallet
          public static let wallet = L10n.tr("Localizable", "nighthawk.settingsTab.display.defaultHomeTab.wallet", fallback: "Wallet")
        }
        public enum Theme {
          /// Cyberpunk
          public static let cyberpunk = L10n.tr("Localizable", "nighthawk.settingsTab.display.theme.cyberpunk", fallback: "Cyberpunk")
          /// Neon chalk on a blackboard.
          public static let cyberpunkDetail = L10n.tr("Localizable", "nighthawk.settingsTab.display.theme.cyberpunkDetail", fallback: "Neon chalk on a blackboard.")
          /// Stealth
          public static let dark = L10n.tr("Localizable", "nighthawk.settingsTab.display.theme.dark", fallback: "Stealth")
          /// System
          public static let `default` = L10n.tr("Localizable", "nighthawk.settingsTab.display.theme.default", fallback: "System")
          /// Cyberpunk in dark mode, Paper in light mode.
          public static let defaultDetail = L10n.tr("Localizable", "nighthawk.settingsTab.display.theme.defaultDetail", fallback: "Cyberpunk in dark mode, Paper in light mode.")
          /// Light
          public static let light = L10n.tr("Localizable", "nighthawk.settingsTab.display.theme.light", fallback: "Light")
          /// Mist neutrals with a graphite accent.
          public static let lightDetail = L10n.tr("Localizable", "nighthawk.settingsTab.display.theme.lightDetail", fallback: "Mist neutrals with a graphite accent.")
          /// Midnight
          public static let midnight = L10n.tr("Localizable", "nighthawk.settingsTab.display.theme.midnight", fallback: "Midnight")
          /// Deeper base with a violet accent.
          public static let midnightDetail = L10n.tr("Localizable", "nighthawk.settingsTab.display.theme.midnightDetail", fallback: "Deeper base with a violet accent.")
          /// Paper
          public static let paper = L10n.tr("Localizable", "nighthawk.settingsTab.display.theme.paper", fallback: "Paper")
          /// Colored pencil on paper.
          public static let paperDetail = L10n.tr("Localizable", "nighthawk.settingsTab.display.theme.paperDetail", fallback: "Colored pencil on paper.")
          /// Theme
          public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.display.theme.title", fallback: "Theme")
        }
      }
      public enum FiatCurrency {
        /// Australian Dollar
        public static let aud = L10n.tr("Localizable", "nighthawk.settingsTab.fiatCurrency.aud", fallback: "Australian Dollar")
        /// Canadian Dollar
        public static let cad = L10n.tr("Localizable", "nighthawk.settingsTab.fiatCurrency.cad", fallback: "Canadian Dollar")
        /// Swiss Franc
        public static let chf = L10n.tr("Localizable", "nighthawk.settingsTab.fiatCurrency.chf", fallback: "Swiss Franc")
        /// Chinese Yuan
        public static let cny = L10n.tr("Localizable", "nighthawk.settingsTab.fiatCurrency.cny", fallback: "Chinese Yuan")
        /// Choose your local currency so that we can show you a close estimate of how much your %@ is worth.
        /// 
        /// When you first open the app, the exchange rate is fetched from CoinGecko API v3 and used to calculate values. Your fund amounts are never revealed to any server.
        public static func description(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.settingsTab.fiatCurrency.description", String(describing: p1), fallback: "Choose your local currency so that we can show you a close estimate of how much your %@ is worth.\n\nWhen you first open the app, the exchange rate is fetched from CoinGecko API v3 and used to calculate values. Your fund amounts are never revealed to any server.")
        }
        /// Euro
        public static let eur = L10n.tr("Localizable", "nighthawk.settingsTab.fiatCurrency.eur", fallback: "Euro")
        /// British Pound
        public static let gbp = L10n.tr("Localizable", "nighthawk.settingsTab.fiatCurrency.gbp", fallback: "British Pound")
        /// Hong Kong Dollar
        public static let hkd = L10n.tr("Localizable", "nighthawk.settingsTab.fiatCurrency.hkd", fallback: "Hong Kong Dollar")
        /// Indian Rupee
        public static let inr = L10n.tr("Localizable", "nighthawk.settingsTab.fiatCurrency.inr", fallback: "Indian Rupee")
        /// Japanese Yen
        public static let jpy = L10n.tr("Localizable", "nighthawk.settingsTab.fiatCurrency.jpy", fallback: "Japanese Yen")
        /// Korean Won
        public static let krw = L10n.tr("Localizable", "nighthawk.settingsTab.fiatCurrency.krw", fallback: "Korean Won")
        /// Off
        public static let off = L10n.tr("Localizable", "nighthawk.settingsTab.fiatCurrency.off", fallback: "Off")
        /// Singapore Dollar
        public static let sgd = L10n.tr("Localizable", "nighthawk.settingsTab.fiatCurrency.sgd", fallback: "Singapore Dollar")
        /// United States Dollar
        public static let usd = L10n.tr("Localizable", "nighthawk.settingsTab.fiatCurrency.usd", fallback: "United States Dollar")
      }
      public enum Security {
        /// %@ disabled
        public static func biometricsDisabled(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.settingsTab.security.biometricsDisabled", String(describing: p1), fallback: "%@ disabled")
        }
        /// %@ enabled
        public static func biometricsEnabled(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.settingsTab.security.biometricsEnabled", String(describing: p1), fallback: "%@ enabled")
        }
        /// Biometrics
        public static let biometricsTitle = L10n.tr("Localizable", "nighthawk.settingsTab.security.biometricsTitle", fallback: "Biometrics")
        /// Face ID / Touch ID is not configured on this device. You can still protect the wallet with a 6-digit App PIN below.
        public static let biometricsUnavailable = L10n.tr("Localizable", "nighthawk.settingsTab.security.biometricsUnavailable", fallback: "Face ID / Touch ID is not configured on this device. You can still protect the wallet with a 6-digit App PIN below.")
        /// Authenticate to disable %@
        public static func disableValidationReason(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.settingsTab.security.disableValidationReason", String(describing: p1), fallback: "Authenticate to disable %@")
        }
        /// Authenticate to enable %@
        public static func enableValidationReason(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.settingsTab.security.enableValidationReason", String(describing: p1), fallback: "Authenticate to enable %@")
        }
        /// Change PIN
        public static let pinChange = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinChange", fallback: "Change PIN")
        /// Confirm
        public static let pinConfirm = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinConfirm", fallback: "Confirm")
        /// Locks wallet launch and resume after 10 minutes away. Stored in Keychain as a salted PBKDF2-SHA256 hash.
        public static let pinDescription = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinDescription", fallback: "Locks wallet launch and resume after 10 minutes away. Stored in Keychain as a salted PBKDF2-SHA256 hash.")
        /// Disable PIN
        public static let pinDisable = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinDisable", fallback: "Disable PIN")
        /// Enabled
        public static let pinEnabled = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinEnabled", fallback: "Enabled")
        /// Incorrect current PIN.
        public static let pinErrorCurrentIncorrect = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinErrorCurrentIncorrect", fallback: "Incorrect current PIN.")
        /// Enter exactly %@ digits.
        public static func pinErrorDigits(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.settingsTab.security.pinErrorDigits", String(describing: p1), fallback: "Enter exactly %@ digits.")
        }
        /// Incorrect PIN.
        public static let pinErrorIncorrect = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinErrorIncorrect", fallback: "Incorrect PIN.")
        /// Too many attempts. Try again in %@.
        public static func pinErrorLockedOut(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.settingsTab.security.pinErrorLockedOut", String(describing: p1), fallback: "Too many attempts. Try again in %@.")
        }
        /// PINs did not match. Try again.
        public static let pinErrorMismatch = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinErrorMismatch", fallback: "PINs did not match. Try again.")
        /// New PINs did not match. Try again.
        public static let pinErrorNewMismatch = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinErrorNewMismatch", fallback: "New PINs did not match. Try again.")
        /// Could not store PIN in Keychain.
        public static let pinErrorStoreKeychain = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinErrorStoreKeychain", fallback: "Could not store PIN in Keychain.")
        /// Could not update PIN in Keychain.
        public static let pinErrorUpdateKeychain = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinErrorUpdateKeychain", fallback: "Could not update PIN in Keychain.")
        /// Off
        public static let pinOff = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinOff", fallback: "Off")
        /// Re-enter your new 6-digit PIN
        public static let pinPromptChangeConfirm = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinPromptChangeConfirm", fallback: "Re-enter your new 6-digit PIN")
        /// Enter your current 6-digit PIN
        public static let pinPromptChangeCurrent = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinPromptChangeCurrent", fallback: "Enter your current 6-digit PIN")
        /// Enter your new 6-digit PIN
        public static let pinPromptChangeNew = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinPromptChangeNew", fallback: "Enter your new 6-digit PIN")
        /// Enter your current PIN to disable
        public static let pinPromptDisable = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinPromptDisable", fallback: "Enter your current PIN to disable")
        /// Re-enter your 6-digit PIN to confirm
        public static let pinPromptSetupConfirm = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinPromptSetupConfirm", fallback: "Re-enter your 6-digit PIN to confirm")
        /// Enter a new 6-digit PIN
        public static let pinPromptSetupEnter = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinPromptSetupEnter", fallback: "Enter a new 6-digit PIN")
        /// Enter your 6-digit PIN to verify
        public static let pinPromptVerify = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinPromptVerify", fallback: "Enter your 6-digit PIN to verify")
        /// Set 6-digit PIN
        public static let pinSet = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinSet", fallback: "Set 6-digit PIN")
        /// App PIN disabled.
        public static let pinStatusDisabled = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinStatusDisabled", fallback: "App PIN disabled.")
        /// 6-digit App PIN enabled.
        public static let pinStatusEnabled = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinStatusEnabled", fallback: "6-digit App PIN enabled.")
        /// App PIN updated.
        public static let pinStatusUpdated = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinStatusUpdated", fallback: "App PIN updated.")
        /// PIN verified.
        public static let pinStatusVerified = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinStatusVerified", fallback: "PIN verified.")
        /// App PIN (6-digit)
        public static let pinTitle = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinTitle", fallback: "App PIN (6-digit)")
        /// Verify PIN
        public static let pinVerify = L10n.tr("Localizable", "nighthawk.settingsTab.security.pinVerify", fallback: "Verify PIN")
      }
      public enum SyncNotifications {
        /// When Nighthawk wallet is closed for a long period of time, then it will take longer to start up when you do want to use it.
        public static let description = L10n.tr("Localizable", "nighthawk.settingsTab.syncNotifications.description", fallback: "When Nighthawk wallet is closed for a long period of time, then it will take longer to start up when you do want to use it.")
        /// Allow sync notifications to remind you to open the wallet every month.
        public static let monthlyDescription = L10n.tr("Localizable", "nighthawk.settingsTab.syncNotifications.monthlyDescription", fallback: "Allow sync notifications to remind you to open the wallet every month.")
        /// Monthly
        public static let monthlyOption = L10n.tr("Localizable", "nighthawk.settingsTab.syncNotifications.monthlyOption", fallback: "Monthly")
        /// Off
        public static let offOption = L10n.tr("Localizable", "nighthawk.settingsTab.syncNotifications.offOption", fallback: "Off")
        /// Allow sync notifications to remind you to open the wallet every week.
        public static let weeklyDescription = L10n.tr("Localizable", "nighthawk.settingsTab.syncNotifications.weeklyDescription", fallback: "Allow sync notifications to remind you to open the wallet every week.")
        /// Weekly
        public static let weeklyOption = L10n.tr("Localizable", "nighthawk.settingsTab.syncNotifications.weeklyOption", fallback: "Weekly")
        public enum Notification {
          /// Open Nighthawk and sync your wallet so your funds are ready to spend when you need them!
          public static let detail = L10n.tr("Localizable", "nighthawk.settingsTab.syncNotifications.notification.detail", fallback: "Open Nighthawk and sync your wallet so your funds are ready to spend when you need them!")
          /// Time to sync!
          public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.syncNotifications.notification.title", fallback: "Time to sync!")
        }
        public enum PermissionDeniedAlert {
          /// Nighthawk needs permission in order to send sync notifications. Please open settings and grant the necessary permissions.
          public static let description = L10n.tr("Localizable", "nighthawk.settingsTab.syncNotifications.permissionDeniedAlert.description", fallback: "Nighthawk needs permission in order to send sync notifications. Please open settings and grant the necessary permissions.")
          /// Go to settings
          public static let goToSettings = L10n.tr("Localizable", "nighthawk.settingsTab.syncNotifications.permissionDeniedAlert.goToSettings", fallback: "Go to settings")
          /// Permission denied
          public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.syncNotifications.permissionDeniedAlert.title", fallback: "Permission denied")
        }
        public enum ScheduleNotificationFailedAlert {
          /// We were unable to schedule your sync notification at this time.
          public static let details = L10n.tr("Localizable", "nighthawk.settingsTab.syncNotifications.scheduleNotificationFailedAlert.details", fallback: "We were unable to schedule your sync notification at this time.")
          /// Failed to schedule notification
          public static let title = L10n.tr("Localizable", "nighthawk.settingsTab.syncNotifications.scheduleNotificationFailedAlert.title", fallback: "Failed to schedule notification")
        }
      }
      public enum TorNetwork {
        /// Runs Arti (Rust Tor) inside the app and exposes a loopback SOCKS listener. This is separate from an external Tor/SOCKS app you configure below.
        public static let builtInTorSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.builtInTorSubtitle", fallback: "Runs Arti (Rust Tor) inside the app and exposes a loopback SOCKS listener. This is separate from an external Tor/SOCKS app you configure below.")
        /// Built-in Tor (Arti)
        public static let builtInTorTitle = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.builtInTorTitle", fallback: "Built-in Tor (Arti)")
        /// Optional. Calls send audio and video through this server, so your contact never sees your IP. One server per line, with the username and password in the address.
        public static let callRelayBody = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.callRelayBody", fallback: "Optional. Calls send audio and video through this server, so your contact never sees your IP. One server per line, with the username and password in the address.")
        /// Ready for calls, direct or through Nym or Tor.
        public static let callRelayBoth = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.callRelayBoth", fallback: "Ready for calls, direct or through Nym or Tor.")
        /// Relay server removed.
        public static let callRelayCleared = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.callRelayCleared", fallback: "Relay server removed.")
        /// Used when calls go direct. To route calls through Nym or Tor, also add a turns: server.
        public static let callRelayDirectOnly = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.callRelayDirectOnly", fallback: "Used when calls go direct. To route calls through Nym or Tor, also add a turns: server.")
        /// Each line needs turns:, turn:, stuns: or stun: and a host, with a port from 1 to 65535 if you give one. Google servers are not allowed. For TCP, use turns: instead of turn:.
        public static let callRelayInvalid = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.callRelayInvalid", fallback: "Each line needs turns:, turn:, stuns: or stun: and a host, with a port from 1 to 65535 if you give one. Google servers are not allowed. For TCP, use turns: instead of turn:.")
        /// Used when "Route call relay through Nym/Tor" is on below. For direct calls, also add a turn: server.
        public static let callRelayNetworkOnly = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.callRelayNetworkOnly", fallback: "Used when \"Route call relay through Nym/Tor\" is on below. For direct calls, also add a turn: server.")
        /// No relay set. Calls cannot connect until you add one.
        public static let callRelayNone = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.callRelayNone", fallback: "No relay set. Calls cannot connect until you add one.")
        /// turns:user:password@turn.example.com:443?transport=tcp
        public static let callRelayPlaceholder = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.callRelayPlaceholder", fallback: "turns:user:password@turn.example.com:443?transport=tcp")
        /// Save relay server
        public static let callRelaySave = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.callRelaySave", fallback: "Save relay server")
        /// Relay server saved. It applies to your next call.
        public static let callRelaySaved = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.callRelaySaved", fallback: "Relay server saved. It applies to your next call.")
        /// Call relay (TURN)
        public static let callRelaySection = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.callRelaySection", fallback: "Call relay (TURN)")
        /// STUN servers cannot relay calls. Add a turn: or turns: server.
        public static let callRelayStunOnly = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.callRelayStunOnly", fallback: "STUN servers cannot relay calls. Add a turn: or turns: server.")
        /// Route call relay through %@
        public static func callRelayViaNetwork(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.callRelayViaNetwork", String(describing: p1), fallback: "Route call relay through %@")
        }
        /// Calls reach the relay server over %@ instead of directly, so it never sees your IP. Expect more delay. Needs a turns: server in Call relay above.
        public static func callRelayViaNetworkDesc(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.callRelayViaNetworkDesc", String(describing: p1), fallback: "Calls reach the relay server over %@ instead of directly, so it never sees your IP. Expect more delay. Needs a turns: server in Call relay above.")
        }
        /// Direct (clearnet) connections are permanently disabled in Settings → Advanced.
        public static let directDisabled = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.directDisabled", fallback: "Direct (clearnet) connections are permanently disabled in Settings → Advanced.")
        /// Connects straight to the server. It sees your IP address.
        public static let directSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.directSubtitle", fallback: "Connects straight to the server. It sees your IP address.")
        /// Direct
        public static let directTitle = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.directTitle", fallback: "Direct")
        /// Enable app-wide Tor routing above to use built-in Arti.
        public static let enableTorHint = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.enableTorHint", fallback: "Enable app-wide Tor routing above to use built-in Arti.")
        /// Changing built-in Tor or SOCKS restarts embedded DarkIRC when enabled so P2P/event-graph transport matches. Open Chat to verify green status lights.
        public static let footer = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.footer", fallback: "Changing built-in Tor or SOCKS restarts embedded DarkIRC when enabled so P2P/event-graph transport matches. Open Chat to verify green status lights.")
        /// Wallet, chat, and node traffic go over the Nym mixnet by default, which hides your IP address from servers. Chat reaches the public DarkIRC seeds through that same tunnel. Onion-only peers need Tor. The first connection usually takes a few seconds and can take up to a minute.
        public static let intro = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.intro", fallback: "Wallet, chat, and node traffic go over the Nym mixnet by default, which hides your IP address from servers. Chat reaches the public DarkIRC seeds through that same tunnel. Onion-only peers need Tor. The first connection usually takes a few seconds and can take up to a minute.")
        /// Nym: %@
        public static func nymStatus(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.nymStatus", String(describing: p1), fallback: "Nym: %@")
        }
        /// Mixes packets across five hops. Chat uses the clearnet seeds through the mixnet. Cannot reach .onion addresses.
        public static let nymSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.nymSubtitle", fallback: "Mixes packets across five hops. Chat uses the clearnet seeds through the mixnet. Cannot reach .onion addresses.")
        /// Nym mixnet (recommended)
        public static let nymTitle = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.nymTitle", fallback: "Nym mixnet (recommended)")
        /// The lightwalletd server the wallet syncs from.
        public static let serverSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.serverSubtitle", fallback: "The lightwalletd server the wallet syncs from.")
        /// Server
        public static let serverTitle = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.serverTitle", fallback: "Server")
        /// Loopback address where built-in Arti listens (default 127.0.0.1:9050). Embedded DarkIRC uses this proxy for .onion P2P seeds.
        public static let socksDescriptionEmbedded = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.socksDescriptionEmbedded", fallback: "Loopback address where built-in Arti listens (default 127.0.0.1:9050). Embedded DarkIRC uses this proxy for .onion P2P seeds.")
        /// Host and port of your external Tor or SOCKS proxy. Required when built-in Arti is off.
        public static let socksDescriptionExternal = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.socksDescriptionExternal", fallback: "Host and port of your external Tor or SOCKS proxy. Required when built-in Arti is off.")
        /// SOCKS endpoint
        public static let socksEndpointTitle = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.socksEndpointTitle", fallback: "SOCKS endpoint")
        /// SOCKS host
        public static let socksHost = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.socksHost", fallback: "SOCKS host")
        /// SOCKS port
        public static let socksPort = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.socksPort", fallback: "SOCKS port")
        /// Onion routing through built-in Arti or the SOCKS endpoint below.
        public static let torSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.torSubtitle", fallback: "Onion routing through built-in Arti or the SOCKS endpoint below.")
        /// Tor
        public static let torTitle = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.torTitle", fallback: "Tor")
        /// Use built-in Arti
        public static let useBuiltInArti = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.useBuiltInArti", fallback: "Use built-in Arti")
        /// Used for lightwalletd sync and transaction broadcast. Changing it reconnects the wallet.
        public static let walletNetworkSubtitle = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.walletNetworkSubtitle", fallback: "Used for lightwalletd sync and transaction broadcast. Changing it reconnects the wallet.")
        /// Wallet network
        public static let walletNetworkTitle = L10n.tr("Localizable", "nighthawk.settingsTab.torNetwork.walletNetworkTitle", fallback: "Wallet network")
      }
    }
    public enum Splash {
      /// Continue without Nym
      public static let continueWithoutNym = L10n.tr("Localizable", "nighthawk.splash.continueWithoutNym", fallback: "Continue without Nym")
      /// Enter App PIN
      public static let enterAppPin = L10n.tr("Localizable", "nighthawk.splash.enterAppPin", fallback: "Enter App PIN")
      /// Connecting to the Nym mixnet… %@ s
      public static func nymConnecting(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.splash.nymConnecting", String(describing: p1), fallback: "Connecting to the Nym mixnet… %@ s")
      }
      /// Nym mixnet connection failed
      public static let nymFailed = L10n.tr("Localizable", "nighthawk.splash.nymFailed", fallback: "Nym mixnet connection failed")
      /// Wallet and chat use your regular network for this session. You can switch back to Nym in Settings.
      public static let nymSessionHint = L10n.tr("Localizable", "nighthawk.splash.nymSessionHint", fallback: "Wallet and chat use your regular network for this session. You can switch back to Nym in Settings.")
      /// Taking longer than usual. Keep waiting, or continue without Nym.
      public static let nymSlow = L10n.tr("Localizable", "nighthawk.splash.nymSlow", fallback: "Taking longer than usual. Keep waiting, or continue without Nym.")
      /// Nym: %@
      public static func nymStatus(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.splash.nymStatus", String(describing: p1), fallback: "Nym: %@")
      }
      /// Incorrect PIN. Try again.
      public static let pinErrorIncorrect = L10n.tr("Localizable", "nighthawk.splash.pinErrorIncorrect", fallback: "Incorrect PIN. Try again.")
      /// Enter your 6-digit PIN.
      public static let pinErrorLength = L10n.tr("Localizable", "nighthawk.splash.pinErrorLength", fallback: "Enter your 6-digit PIN.")
      /// Too many attempts. Try again in %@.
      public static func pinErrorLockedOut(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.splash.pinErrorLockedOut", String(describing: p1), fallback: "Too many attempts. Try again in %@.")
      }
      /// Retry
      public static let retry = L10n.tr("Localizable", "nighthawk.splash.retry", fallback: "Retry")
      /// 6-digit PIN
      public static let sixDigitPin = L10n.tr("Localizable", "nighthawk.splash.sixDigitPin", fallback: "6-digit PIN")
      /// Unlock
      public static let unlock = L10n.tr("Localizable", "nighthawk.splash.unlock", fallback: "Unlock")
      public enum Initialization {
        public enum Alert {
          public enum Failed {
            /// Wallet initialisation failed.
            public static let title = L10n.tr("Localizable", "nighthawk.splash.initialization.alert.failed.title", fallback: "Wallet initialisation failed.")
          }
          public enum WalletStateFailed {
            /// App initialisation state: %@.
            public static func message(_ p1: Any) -> String {
              return L10n.tr("Localizable", "nighthawk.splash.initialization.alert.walletStateFailed.message", String(describing: p1), fallback: "App initialisation state: %@.")
            }
          }
        }
      }
    }
    public enum Sync {
      public enum Method {
        /// fetching
        public static let fetching = L10n.tr("Localizable", "nighthawk.sync.method.fetching", fallback: "fetching")
        /// scanning
        public static let scanning = L10n.tr("Localizable", "nighthawk.sync.method.scanning", fallback: "scanning")
        /// Trial decryption
        public static let trialDecrypt = L10n.tr("Localizable", "nighthawk.sync.method.trialDecrypt", fallback: "Trial decryption")
        /// Trial
        public static let trialDecryptShort = L10n.tr("Localizable", "nighthawk.sync.method.trialDecryptShort", fallback: "Trial")
        /// UnifOMR v4
        public static let unifOmr = L10n.tr("Localizable", "nighthawk.sync.method.unifOmr", fallback: "UnifOMR v4")
      }
      public enum Message {
        /// Error: %@
        public static func error(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.sync.message.error", String(describing: p1), fallback: "Error: %@")
        }
        /// Finalizing
        public static let finalizing = L10n.tr("Localizable", "nighthawk.sync.message.finalizing", fallback: "Finalizing")
        /// Preparing to scan
        public static let preparing = L10n.tr("Localizable", "nighthawk.sync.message.preparing", fallback: "Preparing to scan")
        /// Stopped
        public static let stopped = L10n.tr("Localizable", "nighthawk.sync.message.stopped", fallback: "Stopped")
        /// Scanning…%@%%
        public static func sync(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.sync.message.sync", String(describing: p1), fallback: "Scanning…%@%%")
        }
        /// Connecting…
        public static let unprepared = L10n.tr("Localizable", "nighthawk.sync.message.unprepared", fallback: "Connecting…")
        /// Up to date
        public static let uptodate = L10n.tr("Localizable", "nighthawk.sync.message.uptodate", fallback: "Up to date")
      }
    }
    public enum Transaction {
      /// Confirmed
      public static let confirmed = L10n.tr("Localizable", "nighthawk.transaction.confirmed", fallback: "Confirmed")
      /// Failed
      public static let failed = L10n.tr("Localizable", "nighthawk.transaction.failed", fallback: "Failed")
      /// Received
      public static let received = L10n.tr("Localizable", "nighthawk.transaction.received", fallback: "Received")
      /// Receiving
      public static let receiving = L10n.tr("Localizable", "nighthawk.transaction.receiving", fallback: "Receiving")
      /// Sending
      public static let sending = L10n.tr("Localizable", "nighthawk.transaction.sending", fallback: "Sending")
      /// Sent
      public static let sent = L10n.tr("Localizable", "nighthawk.transaction.sent", fallback: "Sent")
    }
    public enum TransactionDetails {
      /// Address
      public static let address = L10n.tr("Localizable", "nighthawk.transactionDetails.address", fallback: "Address")
      /// Block ID
      public static let blockId = L10n.tr("Localizable", "nighthawk.transactionDetails.blockId", fallback: "Block ID")
      /// Confirmations
      public static let confirmations = L10n.tr("Localizable", "nighthawk.transactionDetails.confirmations", fallback: "Confirmations")
      /// Leaving Nighthawk Wallet
      public static let leavingWallet = L10n.tr("Localizable", "nighthawk.transactionDetails.leavingWallet", fallback: "Leaving Nighthawk Wallet")
      /// While usually an acceptable risk, you will be possibly exposing your interest in this transaction id by visiting %@
      public static func leavingWarning(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.transactionDetails.leavingWarning", String(describing: p1), fallback: "While usually an acceptable risk, you will be possibly exposing your interest in this transaction id by visiting %@")
      }
      /// Memo
      public static let memo = L10n.tr("Localizable", "nighthawk.transactionDetails.memo", fallback: "Memo")
      /// Network fee
      public static let networkFee = L10n.tr("Localizable", "nighthawk.transactionDetails.networkFee", fallback: "Network fee")
      /// Transaction details are not available, please wait until scanning is finished
      public static let notAvailable = L10n.tr("Localizable", "nighthawk.transactionDetails.notAvailable", fallback: "Transaction details are not available, please wait until scanning is finished")
      /// Recipient
      public static let recipient = L10n.tr("Localizable", "nighthawk.transactionDetails.recipient", fallback: "Recipient")
      /// Private
      public static let recipientShielded = L10n.tr("Localizable", "nighthawk.transactionDetails.recipientShielded", fallback: "Private")
      /// Reply-to address copied!
      public static let replyToCopied = L10n.tr("Localizable", "nighthawk.transactionDetails.replyToCopied", fallback: "Reply-to address copied!")
      /// Sync method
      public static let syncMethod = L10n.tr("Localizable", "nighthawk.transactionDetails.syncMethod", fallback: "Sync method")
      /// Time (UTC)
      public static let time = L10n.tr("Localizable", "nighthawk.transactionDetails.time", fallback: "Time (UTC)")
      /// Transaction details
      public static let title = L10n.tr("Localizable", "nighthawk.transactionDetails.title", fallback: "Transaction details")
      /// Total amount
      public static let totalAmount = L10n.tr("Localizable", "nighthawk.transactionDetails.totalAmount", fallback: "Total amount")
      /// Transaction ID
      public static let transactionId = L10n.tr("Localizable", "nighthawk.transactionDetails.transactionId", fallback: "Transaction ID")
      /// Unconfirmed
      public static let unconfirmed = L10n.tr("Localizable", "nighthawk.transactionDetails.unconfirmed", fallback: "Unconfirmed")
      /// View on Block Explorer
      public static let viewOnBlockExplorer = L10n.tr("Localizable", "nighthawk.transactionDetails.viewOnBlockExplorer", fallback: "View on Block Explorer")
      /// View TX details
      public static let viewTxDetails = L10n.tr("Localizable", "nighthawk.transactionDetails.viewTxDetails", fallback: "View TX details")
      public enum Fiat {
        /// around %@ %@
        public static func around(_ p1: Any, _ p2: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.transactionDetails.fiat.around", String(describing: p1), String(describing: p2), fallback: "around %@ %@")
        }
      }
    }
    public enum TransactionHistory {
      /// No transactions yet
      public static let empty = L10n.tr("Localizable", "nighthawk.transactionHistory.empty", fallback: "No transactions yet")
      /// Transaction History
      public static let title = L10n.tr("Localizable", "nighthawk.transactionHistory.title", fallback: "Transaction History")
    }
    public enum TransferTab {
      /// Display your QR code or copy your address.
      public static let receiveMoneyDescription = L10n.tr("Localizable", "nighthawk.transferTab.receiveMoneyDescription", fallback: "Display your QR code or copy your address.")
      /// Receive money
      public static let receiveMoneyTitle = L10n.tr("Localizable", "nighthawk.transferTab.receiveMoneyTitle", fallback: "Receive money")
      /// Send and receive DarkFi
      public static let sendAndReceiveDarkFi = L10n.tr("Localizable", "nighthawk.transferTab.sendAndReceiveDarkFi", fallback: "Send and receive DarkFi")
      /// Scan someone's QR code to send them money.
      public static let sendMoneyDescription = L10n.tr("Localizable", "nighthawk.transferTab.sendMoneyDescription", fallback: "Scan someone's QR code to send them money.")
      /// Send money
      public static let sendMoneyTitle = L10n.tr("Localizable", "nighthawk.transferTab.sendMoneyTitle", fallback: "Send money")
      public enum AddMemo {
        /// Add a message to your payment
        public static let addMessageToPayment = L10n.tr("Localizable", "nighthawk.transferTab.addMemo.addMessageToPayment", fallback: "Add a message to your payment")
        /// Include reply-to
        public static let includeReplyTo = L10n.tr("Localizable", "nighthawk.transferTab.addMemo.includeReplyTo", fallback: "Include reply-to")
        /// Reply to: %@
        public static func replyTo(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.transferTab.addMemo.replyTo", String(describing: p1), fallback: "Reply to: %@")
        }
        /// Write something...
        public static let writeSomething = L10n.tr("Localizable", "nighthawk.transferTab.addMemo.writeSomething", fallback: "Write something...")
      }
      public enum Failed {
        /// Cancel
        public static let cancel = L10n.tr("Localizable", "nighthawk.transferTab.failed.cancel", fallback: "Cancel")
        /// Failed
        public static let title = L10n.tr("Localizable", "nighthawk.transferTab.failed.title", fallback: "Failed")
        /// Try again
        public static let tryAgain = L10n.tr("Localizable", "nighthawk.transferTab.failed.tryAgain", fallback: "Try again")
      }
      public enum Recipient {
        /// Add address here
        public static let addAddress = L10n.tr("Localizable", "nighthawk.transferTab.recipient.addAddress", fallback: "Add address here")
        /// Choose who to send it to
        public static let chooseRecipient = L10n.tr("Localizable", "nighthawk.transferTab.recipient.chooseRecipient", fallback: "Choose who to send it to")
        /// Continue
        public static let `continue` = L10n.tr("Localizable", "nighthawk.transferTab.recipient.continue", fallback: "Continue")
        /// Please enter a valid recipient
        public static let invalid = L10n.tr("Localizable", "nighthawk.transferTab.recipient.invalid", fallback: "Please enter a valid recipient")
        /// Label to save
        public static let labelToSave = L10n.tr("Localizable", "nighthawk.transferTab.recipient.labelToSave", fallback: "Label to save")
        /// Paste from clipboard
        public static let pasteFromClipboard = L10n.tr("Localizable", "nighthawk.transferTab.recipient.pasteFromClipboard", fallback: "Paste from clipboard")
        /// Save address
        public static let saveAddress = L10n.tr("Localizable", "nighthawk.transferTab.recipient.saveAddress", fallback: "Save address")
        /// Saved addresses
        public static let savedAddresses = L10n.tr("Localizable", "nighthawk.transferTab.recipient.savedAddresses", fallback: "Saved addresses")
      }
      public enum Review {
        /// Not synced
        public static let notSynced = L10n.tr("Localizable", "nighthawk.transferTab.review.notSynced", fallback: "Not synced")
        /// Scheduled fee (fixed)
        public static let scheduledFee = L10n.tr("Localizable", "nighthawk.transferTab.review.scheduledFee", fallback: "Scheduled fee (fixed)")
        /// Send DarkFi
        public static let send = L10n.tr("Localizable", "nighthawk.transferTab.review.send", fallback: "Send DarkFi")
        /// Sync method
        public static let syncMethod = L10n.tr("Localizable", "nighthawk.transferTab.review.syncMethod", fallback: "Sync method")
        /// Review and send
        public static let title = L10n.tr("Localizable", "nighthawk.transferTab.review.title", fallback: "Review and send")
      }
      public enum Scan {
        /// Scan a Payment Request
        public static let scanPaymentRequest = L10n.tr("Localizable", "nighthawk.transferTab.scan.scanPaymentRequest", fallback: "Scan a Payment Request")
        /// If you have a payment request, you can scan the QR code here to auto-fill all the details.
        public static let scanPaymentRequestDetails = L10n.tr("Localizable", "nighthawk.transferTab.scan.scanPaymentRequestDetails", fallback: "If you have a payment request, you can scan the QR code here to auto-fill all the details.")
      }
      public enum Send {
        /// around %@ %@
        public static func around(_ p1: Any, _ p2: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.transferTab.send.around", String(describing: p1), String(describing: p2), fallback: "around %@ %@")
        }
        /// Choose how much to send
        public static let chooseHowMuch = L10n.tr("Localizable", "nighthawk.transferTab.send.chooseHowMuch", fallback: "Choose how much to send")
        /// Continue
        public static let `continue` = L10n.tr("Localizable", "nighthawk.transferTab.send.continue", fallback: "Continue")
        /// DRK (native)
        public static let drkNative = L10n.tr("Localizable", "nighthawk.transferTab.send.drkNative", fallback: "DRK (native)")
        /// Not enough DRK to pay the fee
        public static let notEnoughDrkForFee = L10n.tr("Localizable", "nighthawk.transferTab.send.notEnoughDrkForFee", fallback: "Not enough DRK to pay the fee")
        /// %@
        public static func proposalFailed(_ p1: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.transferTab.send.proposalFailed", String(describing: p1), fallback: "%@")
        }
        /// Scan a payment code
        public static let scanCode = L10n.tr("Localizable", "nighthawk.transferTab.send.scanCode", fallback: "Scan a payment code")
        /// Spendable balance (incl. tx fee) is %@ %@
        public static func spendableBalance(_ p1: Any, _ p2: Any) -> String {
          return L10n.tr("Localizable", "nighthawk.transferTab.send.spendableBalance", String(describing: p1), String(describing: p2), fallback: "Spendable balance (incl. tx fee) is %@ %@")
        }
        /// Token:
        public static let tokenLabel = L10n.tr("Localizable", "nighthawk.transferTab.send.tokenLabel", fallback: "Token:")
        public enum Toast {
          /// Not enough DRK!
          public static let notEnoughDrk = L10n.tr("Localizable", "nighthawk.transferTab.send.toast.notEnoughDrk", fallback: "Not enough DRK!")
        }
      }
      public enum Sending {
        /// Sending
        public static let title = L10n.tr("Localizable", "nighthawk.transferTab.sending.title", fallback: "Sending")
      }
      public enum Success {
        /// Done
        public static let done = L10n.tr("Localizable", "nighthawk.transferTab.success.done", fallback: "Done")
        /// More details
        public static let moreDetails = L10n.tr("Localizable", "nighthawk.transferTab.success.moreDetails", fallback: "More details")
        /// Success
        public static let title = L10n.tr("Localizable", "nighthawk.transferTab.success.title", fallback: "Success")
      }
    }
    public enum WalletCompanion {
      /// Block %@
      public static func blockHeight(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.walletCompanion.blockHeight", String(describing: p1), fallback: "Block %@")
      }
      /// Clue-key registration failed — retrying automatically
      public static let clueKeyFailed = L10n.tr("Localizable", "nighthawk.walletCompanion.clueKeyFailed", fallback: "Clue-key registration failed — retrying automatically")
      /// Copy memo
      public static let copyMemo = L10n.tr("Localizable", "nighthawk.walletCompanion.copyMemo", fallback: "Copy memo")
      /// Copy TxID
      public static let copyTxId = L10n.tr("Localizable", "nighthawk.walletCompanion.copyTxId", fallback: "Copy TxID")
      /// Clue-key directory is full (512 entries, temporary limit). Sync keeps working; share your private pay key in chat with Nighthawk contacts.
      public static let directoryFull = L10n.tr("Localizable", "nighthawk.walletCompanion.directoryFull", fallback: "Clue-key directory is full (512 entries, temporary limit). Sync keeps working; share your private pay key in chat with Nighthawk contacts.")
      /// Next steps
      public static let nextSteps = L10n.tr("Localizable", "nighthawk.walletCompanion.nextSteps", fallback: "Next steps")
      /// Switch to trial decryption
      public static let overflowAction = L10n.tr("Localizable", "nighthawk.walletCompanion.overflowAction", fallback: "Switch to trial decryption")
      /// More than 20 payments arrived in one sync window (starting at block %@). UnifOMR v4 stopped so no funds are missed. Switching to padded trial decryption reads on from there; the server can observe the pause and recovery download.
      public static func overflowBody(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.walletCompanion.overflowBody", String(describing: p1), fallback: "More than 20 payments arrived in one sync window (starting at block %@). UnifOMR v4 stopped so no funds are missed. Switching to padded trial decryption reads on from there; the server can observe the pause and recovery download.")
      }
      /// UnifOMR v4 paused at block %@
      public static func overflowTitle(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.walletCompanion.overflowTitle", String(describing: p1), fallback: "UnifOMR v4 paused at block %@")
      }
      /// Receive
      public static let receive = L10n.tr("Localizable", "nighthawk.walletCompanion.receive", fallback: "Receive")
      /// Send Again
      public static let sendAgain = L10n.tr("Localizable", "nighthawk.walletCompanion.sendAgain", fallback: "Send Again")
      /// UnifOMR v4 is on, so every visible output in this transfer carries a clue for recipients using UnifOMR v4 on a compatible server.
      public static let shieldedNote = L10n.tr("Localizable", "nighthawk.walletCompanion.shieldedNote", fallback: "UnifOMR v4 is on, so every visible output in this transfer carries a clue for recipients using UnifOMR v4 on a compatible server.")
      /// Synced with UnifOMR v4.
      public static let syncedUnifOmr = L10n.tr("Localizable", "nighthawk.walletCompanion.syncedUnifOmr", fallback: "Synced with UnifOMR v4.")
      /// UnifOMR v4 paused — trial decryption required
      public static let trialActive = L10n.tr("Localizable", "nighthawk.walletCompanion.trialActive", fallback: "UnifOMR v4 paused — trial decryption required")
      /// Trial decrypt
      public static let trialDecrypt = L10n.tr("Localizable", "nighthawk.walletCompanion.trialDecrypt", fallback: "Trial decrypt")
      /// UnifOMR v4
      public static let unifOmr = L10n.tr("Localizable", "nighthawk.walletCompanion.unifOmr", fallback: "UnifOMR v4")
      /// Waiting for a block height
      public static let waitingForHeight = L10n.tr("Localizable", "nighthawk.walletCompanion.waitingForHeight", fallback: "Waiting for a block height")
    }
    public enum WalletCreated {
      /// Backup your wallet
      public static let backup = L10n.tr("Localizable", "nighthawk.walletCreated.backup", fallback: "Backup your wallet")
      /// For the safety of your funds and to prevent unintended consequences, we STRONGLY recommend that you backup your wallet. Please remember, this is a self-custody wallet, and you are solely responsible for managing your funds.
      public static let backupImmediately = L10n.tr("Localizable", "nighthawk.walletCreated.backupImmediately", fallback: "For the safety of your funds and to prevent unintended consequences, we STRONGLY recommend that you backup your wallet. Please remember, this is a self-custody wallet, and you are solely responsible for managing your funds.")
      /// Wallet created! Congratulations!
      public static let title = L10n.tr("Localizable", "nighthawk.walletCreated.title", fallback: "Wallet created! Congratulations!")
    }
    public enum WalletTab {
      /// Receive
      public static let actionReceive = L10n.tr("Localizable", "nighthawk.walletTab.actionReceive", fallback: "Receive")
      /// Request
      public static let actionRequest = L10n.tr("Localizable", "nighthawk.walletTab.actionRequest", fallback: "Request")
      /// Send
      public static let actionSend = L10n.tr("Localizable", "nighthawk.walletTab.actionSend", fallback: "Send")
      /// DRK
      public static let drk = L10n.tr("Localizable", "nighthawk.walletTab.drk", fallback: "DRK")
      /// No transactions yet
      public static let noTransactions = L10n.tr("Localizable", "nighthawk.walletTab.noTransactions", fallback: "No transactions yet")
      /// Recent activity
      public static let recentActivity = L10n.tr("Localizable", "nighthawk.walletTab.recentActivity", fallback: "Recent activity")
      /// Chain Reorg Recovery
      public static let reorgTitle = L10n.tr("Localizable", "nighthawk.walletTab.reorgTitle", fallback: "Chain Reorg Recovery")
      /// Swipe left to show your balance
      public static let swipeToShowBalances = L10n.tr("Localizable", "nighthawk.walletTab.swipeToShowBalances", fallback: "Swipe left to show your balance")
      /// Synced · Block %@
      public static func syncedBlock(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.walletTab.syncedBlock", String(describing: p1), fallback: "Synced · Block %@")
      }
      /// Sync Error
      public static let syncError = L10n.tr("Localizable", "nighthawk.walletTab.syncError", fallback: "Sync Error")
      /// Syncing %@%% · Block %@
      public static func syncingBlock(_ p1: Any, _ p2: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.walletTab.syncingBlock", String(describing: p1), String(describing: p2), fallback: "Syncing %@%% · Block %@")
      }
      /// Syncing %@%%
      public static func syncingPercent(_ p1: Any) -> String {
        return L10n.tr("Localizable", "nighthawk.walletTab.syncingPercent", String(describing: p1), fallback: "Syncing %@%%")
      }
      /// Lightwalletd stale or unreachable
      public static let syncStale = L10n.tr("Localizable", "nighthawk.walletTab.syncStale", fallback: "Lightwalletd stale or unreachable")
      /// Sync Stopped
      public static let syncStopped = L10n.tr("Localizable", "nighthawk.walletTab.syncStopped", fallback: "Sync Stopped")
      /// Tap to send
      public static let tapToSend = L10n.tr("Localizable", "nighthawk.walletTab.tapToSend", fallback: "Tap to send")
      /// Testnet
      public static let testnetBadge = L10n.tr("Localizable", "nighthawk.walletTab.testnetBadge", fallback: "Testnet")
      /// Tokens
      public static let tokens = L10n.tr("Localizable", "nighthawk.walletTab.tokens", fallback: "Tokens")
      /// Total balance
      public static let totalBalance = L10n.tr("Localizable", "nighthawk.walletTab.totalBalance", fallback: "Total balance")
      /// Lightwalletd unreachable — check Change Server or Network privacy.
      public static let unreachableBanner = L10n.tr("Localizable", "nighthawk.walletTab.unreachableBanner", fallback: "Lightwalletd unreachable — check Change Server or Network privacy.")
      /// View transaction history
      public static let viewTransactionHistory = L10n.tr("Localizable", "nighthawk.walletTab.viewTransactionHistory", fallback: "View transaction history")
      public enum Addresses {
        /// Copied to clipboard!
        public static let copiedToClipboard = L10n.tr("Localizable", "nighthawk.walletTab.addresses.copiedToClipboard", fallback: "Copied to clipboard!")
        /// Copy
        public static let copy = L10n.tr("Localizable", "nighthawk.walletTab.addresses.copy", fallback: "Copy")
        /// Loading…
        public static let loading = L10n.tr("Localizable", "nighthawk.walletTab.addresses.loading", fallback: "Loading…")
        /// DarkFi address to receive funds
        public static let receiveAddress = L10n.tr("Localizable", "nighthawk.walletTab.addresses.receiveAddress", fallback: "DarkFi address to receive funds")
      }
    }
    public enum Welcome {
      /// Create Wallet
      public static let create = L10n.tr("Localizable", "nighthawk.welcome.create", fallback: "Create Wallet")
      /// Restore From Backup
      public static let restore = L10n.tr("Localizable", "nighthawk.welcome.restore", fallback: "Restore From Backup")
      /// This app is free software. Use is covered only by its license.
      public static let terms1 = L10n.tr("Localizable", "nighthawk.welcome.terms1", fallback: "This app is free software. Use is covered only by its license.")
      public enum Carousel {
        /// All transactions are fully private. No transparent addresses, no metadata leaks. Your financial life stays yours.
        public static let body1 = L10n.tr("Localizable", "nighthawk.welcome.carousel.body1", fallback: "All transactions are fully private. No transparent addresses, no metadata leaks. Your financial life stays yours.")
        /// The wallet connects through Nym or Tor. A server delivers the blocks. Your spending keys never leave your phone.
        public static let body2 = L10n.tr("Localizable", "nighthawk.welcome.carousel.body2", fallback: "The wallet connects through Nym or Tor. A server delivers the blocks. Your spending keys never leave your phone.")
        /// Send end-to-end encrypted messages via DarkIRC. Private communication built into your wallet.
        public static let body3 = L10n.tr("Localizable", "nighthawk.welcome.carousel.body3", fallback: "Send end-to-end encrypted messages via DarkIRC. Private communication built into your wallet.")
        /// Private by Default
        public static let title1 = L10n.tr("Localizable", "nighthawk.welcome.carousel.title1", fallback: "Private by Default")
        /// Private Connection
        public static let title2 = L10n.tr("Localizable", "nighthawk.welcome.carousel.title2", fallback: "Private Connection")
        /// Encrypted Chat
        public static let title3 = L10n.tr("Localizable", "nighthawk.welcome.carousel.title3", fallback: "Encrypted Chat")
      }
      public enum Initialization {
        public enum Alert {
          public enum CantCreateNewWallet {
            /// Can't create new wallet. Error: %@ (code: %@)
            public static func message(_ p1: Any, _ p2: Any) -> String {
              return L10n.tr("Localizable", "nighthawk.welcome.initialization.alert.cantCreateNewWallet.message", String(describing: p1), String(describing: p2), fallback: "Can't create new wallet. Error: %@ (code: %@)")
            }
          }
          public enum Failed {
            /// Wallet initialisation failed.
            public static let title = L10n.tr("Localizable", "nighthawk.welcome.initialization.alert.failed.title", fallback: "Wallet initialisation failed.")
          }
        }
      }
    }
  }
}
// swiftlint:enable explicit_type_interface function_parameter_count identifier_name line_length
// swiftlint:enable nesting type_body_length type_name vertical_whitespace_opening_braces

// MARK: - Implementation Details

extension L10n {
  private static func tr(_ table: String, _ key: String, _ args: CVarArg..., fallback value: String) -> String {
    let format = BundleToken.bundle.localizedString(forKey: key, value: value, table: table)
    return String(format: format, locale: Locale.current, arguments: args)
  }
}

// swiftlint:disable convenience_type
private final class BundleToken {
  static let bundle: Bundle = {
    #if SWIFT_PACKAGE
    return Bundle.module
    #else
    return Bundle(for: BundleToken.self)
    #endif
  }()
}
// swiftlint:enable convenience_type
