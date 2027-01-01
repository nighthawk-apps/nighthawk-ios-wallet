# Security model

What the iOS app protects, how, and what is left. Report problems privately as described in [SECURITY.md](../SECURITY.md).

## What is protected

| Asset | Where it is | Protection |
|---|---|---|
| 22-word recovery phrase, wallet password | Keychain | `WhenUnlockedThisDeviceOnly`: readable only while this phone is unlocked, and in no backup |
| PIN | Keychain | PBKDF2-HMAC-SHA256 with 100,000 rounds and a random salt; the PIN itself is not stored |
| Contacts, chat keys, relay login | Keychain | the same |
| Wallet database and block cache | App folder | See [cache-encryption.md](cache-encryption.md) |
| Messages, unsent messages | App folder | AES-GCM with a Keychain key, plus complete file protection |

## Trust boundaries

- **The phone.** The app sandbox keeps other apps out. A jailbroken or compromised phone is out of scope.
- **The server.** `darkfi-lightwalletd` sees block ranges and broadcasts, never keys. It is identified by a pinned certificate, and the app refuses plain `http://` except on loopback.
- **The network.** Nym or Tor hides the IP address.
- **Chat peers.** Public channels are public. Direct messages are encrypted to the contact; others can see that an encrypted message exists.
- **Nearby radios.** Bluetooth carries only ciphertext after the handshake.
- **Call relay.** Sees both IP addresses and the traffic pattern, not the sound or picture. See [calls](readme-extended.md#nighthawk-id-and-calls-privacy).

## Privacy network defaults

Mobile (iOS and Android) defaults to **Nym**. Desktop defaults to **Tor**. Both routes stay selectable in Settings → Network, and Direct remains an explicit choice.

Nym is the phone default because a wallet sync, a chat session, and a price quote are short bursts that fit the mixnet and its free quota for small mobile transactions. The in-process Nym client hides the phone's IP from lightwalletd and from DarkIRC seeds without asking the user to run a separate app. Tor stays available for `.onion` servers and for anyone who prefers onion routing.

Desktop defaults to Tor because a desktop session stays open longer and moves more traffic (sync, DarkIRC, and mining). Tor's onion routing is the established default for that always-on desktop workload, while Nym's free quota is sized for mobile transaction volumes. Desktop can still switch to Nym in Settings.

## Controls in the app

- Five wrong PINs lock the app for 30 seconds. Every further lockout doubles the time, up to 15 minutes. The counter is in the Keychain.
- The app asks for Face ID, Touch ID or the PIN at start and after 10 minutes away, and again before it sends, broadcasts a DAO transaction, issues a token or shows the recovery phrase. A call that rings does not hold the lock off.
- The recovery phrase and DAO keys are covered while the screen is recorded, mirrored or captured. iOS does not let an app block screenshots.
- Copied secrets leave the clipboard after a minute and stay on this device.
- Answering a call from a notification needs an unlocked app when a lock is set. The lock screen does not show who is calling.
- Only `drk:`, `nighthawk://card` and `nighthawk://contact` links are accepted, with limits on every field. An unsigned contact link can add a DM key and nothing else.
- Fiat prices use a pinned certificate and never go out directly unless Direct is the chosen route.
- Release builds write nothing to the system log.

The sync engine in Blackhawk adds its own checks: parent hashes of every block, rollback on a reorganisation, the network and chain of the wallet, and padded requests. Android documents them in [its security model](https://github.com/nighthawk-apps/nighthawk-android-wallet/blob/nighthawk-dark/docs/security-threat-model.md#controls-in-the-sync-engine-blackhawk).

## What is left

- A 6-digit PIN protects against a person holding the phone, not against someone who can read the Keychain of a compromised one.
- A crash in the native library ends the whole app, because everything runs in one process.
- The price service can change its certificate before an app update ships; prices then disappear.
- With UnifOMR v4 on, payments from senders that do not use it stay invisible in compact windows until it is switched off. The wallet never falls back silently to trial decryption or `GetCompactOutputBodies`.
- UnifOMR v4 is built for busy chains and uploads ~31.1 MiB of session keys daily over Nym or Tor; on a quiet chain it costs more total traffic than padded trial decryption.
- Each UnifOMR v4 window returns up to 20 matches. Exceeding the cap (or a placement failure) pauses sync visibly at `omr_overflow_height`; the server can observe the pause and any user-initiated recovery download with padded trial decryption.
- The server clue-key directory holds up to 512 entries (temporary limit). When full, registration fails non-blockingly and sync continues; chat contacts with the `"omr4"` capability can exchange clue keys directly.
- Sharing a clue key in chat (`NHCLUE1:`) links your chat identity (`NHID` / DM key) to that DarkFi payment address. The app shares it only when you request a payment in an `"omr4"` Double Ratchet DM or explicitly tap **Share Private Pay Key** after the privacy disclosure.
- Payment notices (`NHPAY1:`) are verified strictly locally against normal sync state with zero targeted RPCs. The sender-claimed `tx_hash` is never shown as verified, and synthetic `notice:...` transaction IDs are never displayed, copied, or opened in a block explorer. Legacy `nh-receipt:v1` messages are read-only and marked **Unverified chat status**.
- **DarkFi payments are not post-quantum.** UnifOMR v4 detection and Nighthawk DM/TLS transport use lattice-based cryptography, but DarkFi payment keys, note encryption, signatures, and Halo2 proofs use Pasta elliptic curves.
- A contact who has your Nighthawk ID can recognise you wherever you use it.
