# What the iOS app does

Everything here is in the app that this branch builds. Current release: **3.4.01** (`30400801`). Newer than 3.4.00: sending asks for the PIN when Face ID is not set up, a lost payment answer is not offered again, a restored wallet with an unknown birthday scans from the start, and a ringing call no longer holds the lock off. The GitHub tag is `v3.4.01`. TestFlight received that build on 2026-12-29. A separate mainnet edition exists for when DarkFi mainnet does.

The app opens on **Chat**; Settings → Display can change that to Wallet. The tabs are **Chat · Wallet · DEX · DAO · Settings**. On an iPad or a wide window they become a side rail.

## Wallet

| Feature | Notes |
|---|---|
| Create a wallet | 22-word DarkFi recovery phrase. A check of the words is required before the app opens |
| Restore a wallet | From the 22 words, with an optional birthday height so sync starts later |
| Send | DRK or any custom token, to a `drk:` address, a QR code or a contact. The fee is estimated first, and small coins are combined when one is not enough |
| Memo | Up to 255 bytes of UTF-8 text, encrypted to the recipient |
| Request and receive | A QR code with your address, and new addresses for the same wallet. A request is a `drk:<address>?amount=&memo=` link |
| History | Status, fee, height, memo, recipient of outgoing payments, contract type, and a link to the DarkFi explorer |
| Balance | DRK plus a list of custom tokens. Fiat prices are off until you pick a currency |
| Backup | Show the words again after authentication, or export a password-protected PDF |
| Rescan | Settings → Advanced → Rescan scans the chain again from the birthday height |

## Sync

- Trial decryption is the default. The app downloads compact blocks in padded ranges and checks every note on the phone.
- **UnifOMR v4** is opt-in under Settings → Advanced and built for busy chains. It uploads ~31.1 MiB of session keys daily over Nym or Tor, so quiet chains cost more total traffic than normal sync. It returns up to 20 matches per window and pauses visibly if more arrive (the server can observe the pause and any recovery download to padded trial decryption). The clue-key directory holds up to 512 entries (temporary limit); chat contacts with the `"omr4"` capability can exchange clue keys directly. Only payments from senders who also use UnifOMR v4 on that server arrive through windows. DarkFi payments are not post-quantum. Read the [specification](https://github.com/nighthawk-apps/darkfi-lightwalletd/blob/main/docs/unifomr-v4.md) first.
- The sync view shows the current block and the state. It says so when the server itself has not reached its DarkFi node recently.
- A chain reorganisation is detected and rolled back.
- iOS may let the app refresh in the background, at most every 15 minutes and usually much less often. Sync stops when the app is closed.

## Chat

| Feature | Notes |
|---|---|
| Public channels | DarkIRC runs inside the app. `#nighthawk` plus the upstream channel list. Channel text is public |
| Direct messages | Encrypted with ChaChaBox, and with the Double Ratchet between Nighthawk contacts |
| Nighthawk ID and contact cards | A signed `nighthawk://card` link or QR code carries the ID and keys. An unsigned `nighthawk://contact` link only carries a DM key |
| Safety number | Compare it with a contact to rule out a swapped key |
| Payments in chat | Request, pay, local-only `NHPAY1:` payment notices (with unverified sender-claimed `tx_hash` kept collapsed), explicit `NHCLUE1:` private pay key sharing for `"omr4"` Double Ratchet contacts, and read-only legacy receipt cards labeled unverified |
| Offline queue | Messages written without a connection are stored encrypted and sent later |
| Nearby mesh (beta) | DarkIRC over Bluetooth between nearby phones, also with Android |
| `fud://` offers | Recognised, not downloaded |

There is no push service, so messages arrive while the app runs. See [darkirc-ios.md](darkirc-ios.md#in-the-background).

## Calls (experimental)

One-to-one voice and video between Nighthawk contacts on iOS and Android, version 3.3.04 or newer. Set-up travels inside the encrypted direct message, and both phones show a code to compare. Media goes through a TURN relay that you set in Settings → Network, because none is built in. [What each side can see](readme-extended.md#nighthawk-id-and-calls-privacy). A call can ring only while the app is running. Desktop cannot take part in calls.

## DAO and tokens

- Create a DAO, import one from a file, and share access by role: proposer, voter or executor.
- Each DAO has a **star sign**, a small constellation computed from its id. It is the same in every member's app, so two DAOs with one name can be told apart.
- **Needs you** on the DAO tab lists votes you have not cast and passed proposals you can pay out.
- A proposal shows how the vote stands: yes share against the share it needs, votes still missing for the quorum, voting time left, and how you voted. Reading the votes takes the DAO's votes key; without it the app says so. The pay-out button appears only when the network would accept the payment.
- Fund the treasury, propose a payment, vote and pay out, including early pay-out once the early quorum is met.
- Issue a custom token, mint more of it, or freeze the supply.

Only the wallet that proposed a payment knows its amount and recipient, so that wallet usually pays it out.

## Privacy and security

- Nym by default, or Tor (Arti) or a direct connection, for the wallet, chat and prices together. **Disable Direct Connections** blocks the last one for good.
- Remote servers must match a pinned TLS certificate.
- A 6-digit PIN with increasing lockouts, or Face ID and Touch ID. The app locks at start and after 10 minutes away. Sending, every DAO transaction, issuing a token and showing the recovery phrase ask again.
- The recovery phrase is hidden while the screen is recorded, mirrored or captured. Copied text leaves the clipboard after a minute and is not shared with other Apple devices.
- No analytics or crash reporting.

## Also

Five themes, 41 translations, two app icons, and a setting that keeps the screen on.

## Not available

| Missing | State |
|---|---|
| Atomic swaps and the DEX | The DEX tab is a placeholder. The protocol supports swaps; no Nighthawk app has a screen for them |
| Several accounts in one app | One wallet per edition |
| Messages and calls while the app is closed | Needs a push service, which would see who is messaged |
| Mining, or a full node on the phone | Mining is in the desktop app |
| DAO proposals other than payments | The contract supports generic calls; the app has no screen for them |

When a feature moves between these lists, change this file in the same commit.
