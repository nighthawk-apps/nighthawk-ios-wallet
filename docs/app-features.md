# What the iOS app does

Everything here is in the app that this branch builds. Newer than release 3.3.04: star signs, **Needs you**, the state of a vote, and block dates in the history. The testnet edition is on TestFlight. A separate mainnet edition exists for when DarkFi mainnet does.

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
- **UnifOMR v3** is opt-in under Settings → Advanced. The server finds the payments without learning which are yours, but only for senders that also use UnifOMR on that server. Read the [limits](https://github.com/nighthawk-apps/darkfi-lightwalletd/blob/main/docs/unifomr_mvp_limits.md) first.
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
| Payments in chat | Request, pay and receipt cards |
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
