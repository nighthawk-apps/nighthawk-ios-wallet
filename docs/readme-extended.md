# Nighthawk iOS — Extended Documentation

Detailed privacy architecture, workspace layout, build scripts, tooling, wallet/chat/DAO behavior, UniFFI bridge, TLS pinning, sync/OMR matrices, known issues, disclosure policy, and disclaimers moved out of [`README.md`](../README.md).

## Privacy architecture

- **Shielded-only ZK base layer (DarkFi Halo2):** Every transfer, custom token mint/send, and DAO governance action is shielded inside Halo2 zero-knowledge proofs against the global Merkle tree. Unlike Zcash, there are no transparent `t-addr` pools, no multi-pool value splits, and no TEX-style forced deshielding; unlike Monero (pre-FCMP++), anonymity sets are not limited to finite decoy ring signatures; unlike Namada/Penumbra/Pirate Chain, full-stack privacy extends seamlessly from shielded assets and DAOs into native P2P chat.
- **Network privacy on by default:** Routes wallet sync, broadcast, DarkIRC chat, and SPKI-pinned fiat quotes over the **Nym mixnet** by default, with atomic switching to embedded **Arti (Tor)** and a persistent **Settings → Advanced → Disable Direct Connections** lock. Release builds suppress unified logs; zero telemetry SDKs are included.
- **Private light-client sync:** Padded trial decryption runs by default; opt-in **UnifOMR v2 (Param2, ePrint 2026/910)** uses power-of-2 padded windows, a recipient-signed clue-key directory looked up by bucket, and fixed-shape message PIR: one Round-2 request of the same size whether or not anything matched.
- **Encrypted P2P chat & BLE mesh:** In-process DarkIRC over Nym or Tor `.onion` seeds with `ChaChaBox` DMs upgraded automatically for Nighthawk contacts via a wallet-level **Double Ratchet (`NHDR1:`)**, plus offline BLE EventGraph gossip with optional peer static-key pinning.

## Nighthawk ID and calls (privacy)

**Experimental.** Test builds only. Two-phone audio has reached call setup and an SAS code. The media path has not stayed linked on device, so this is not a finished call product.

**Nighthawk ID (`nhid1…`) is a stable chat name, not a spend key and not a hidden tracker.**

- It is derived from the 22-word seed in its own domain (`nighthawk-nhid-root-v1`). Spend keys use a different domain. Knowing `nhid1…` does not let someone spend, and it does not show a balance.
- The same seed produces the same ID on another phone. A seed backup is also a backup of the chat identity. Chat stores the derived root, not the 22 words.
- The signed contact card carries the ID, the DM public key, an epoch, capabilities, an optional nickname, and a signature. It does not carry a `drk:` address. Payments stay as fresh invoices inside the DM.
- There is no Nighthawk directory that looks the ID up. It becomes recognizable only after you share it. Everyone you give it to can later tell it is the same person, and they can compare notes. Publishing it next to a real name makes it a public handle.
- Nym or Tor still hides the network path. The ID does not hide that you use DarkIRC.

**Voice and video are not a Nighthawk account server.**

- Setup is a short `NHCALL2` message inside the encrypted DarkIRC direct message (who is calling, audio or video, and the fingerprints behind the safety code). Both sides fix their share of the safety code before they see the other's, so nobody in the middle can try codes until one matches. Versions before `NHCALL2` cannot call these.
- Sound and picture are encrypted on the two phones (DTLS, then SRTP). Voice is Opus. Video is H.264.
- The default path sends those encrypted packets through a **TURN relay**. The other phone does not see your IP. The relay sees IP addresses, packet sizes, and timing. It does not get the call keys.
- Direct phone-to-phone media is opt-in. That path shows your IP to the peer. Google STUN/TURN hosts are rejected.
- Set the relay in **Settings → Network → Call relay (TURN)**, one address per line with the username and password in it, for example `turns:user:password@turn.example.com:443?transport=tcp`. A plain `turn:` server is used for direct calls. A `turns:` server is used when **Route call relay through Nym/Tor** is on further down the same screen, or when **Disable direct connections** is on in **Settings → Advanced**. No relay is built in, so calls cannot connect until one is set.
- The lock-screen call notification uses a generic title. The peer name stays off the lock screen. The incoming ring uses playback so it can continue while the screen is locked.

### Who sees your IP during a call, including unanswered calls

**Default (TURN relay only):** the contact never gets your IP, whether or not the call is picked up.

- The `NHCALL2` offer carries no addresses. It holds only the call ID, the time, the ICE login values, the DTLS fingerprint, the commitment to the safety code, and the audio/video flag.
- In relay-only mode the phone never creates a candidate for its own address. The only candidate it sends is the relay address the TURN server gives it: the TURN server's IP and port, not yours.
- **Caller:** the relay candidate goes out with the offer, before the other phone is answered. The contact learns only which TURN server you use.
- **Callee:** nothing is sent back while the phone rings. Candidates go out only after you accept.
- Incoming direct-address candidates are rejected under this policy.

**If direct P2P is turned on** (off by default, and always off when direct connections are disabled):

- The **caller's** own address goes out with the offer, so the contact gets it even if they never pick up. It is the phone's current network address: usually a private LAN address on Wi-Fi, and on mobile data whatever the carrier assigned, which can be a public IP.
- The **callee's** address is still held back until they accept.
- One side turning the option on is enough to expose that side's address.

**The TURN server operator** sees each phone's real IP, starting before the call is answered. The caller's phone contacts its TURN server as soon as it dials. The ringing phone sets up the call engine for the incoming offer and contacts its own TURN server right away. This exposure is to whoever runs the TURN server, not to the contact.

## Repository layout & prerequisites

```text
parent/
  blackhawk/                 # standalone FFI + UnifOMR core + third_party/darkfi (required)
  darkfi-lightwalletd/       # gRPC lightwalletd
  nighthawk-ios-wallet/      # this repo
  nighthawk-android-wallet/
  nighthawk-desktop/
  moonshine/
```

| Requirement | Notes |
|---|---|
| **macOS + Xcode** | Minimum deployment target iOS `17.0`; uses latest installed iOS base SDK |
| **Rust + iOS targets** | Stable toolchain + `aarch64-apple-ios` & `aarch64-apple-ios-sim` (uses local `CARGO_HOME=.cargo-home`) |
| **SwiftGen & SwiftLint** | `brew install swiftgen swiftlint` (symlink to `/usr/local/bin` if Xcode build phases expect it; see [`SWIFTLINT.md`](../SWIFTLINT.md)) |
| **Code signing** | Apple Development certificate + `DEVELOPMENT_TEAM` in Xcode project |

## Build scripts & CLI commands

| Script | Purpose |
|---|---|
| [`scripts/build-darkfi-mobile-ffi-ios.sh`](../scripts/build-darkfi-mobile-ffi-ios.sh) | Cross-compiles `blackhawk` (`--features darkirc,nym`) for device + simulator, regenerates `blackhawk.swift` / `blackhawkFFI.h`, and packages `DarkfiCore.xcframework` |
| [`scripts/deploy-ios-device.sh`](../scripts/deploy-ios-device.sh) | Clean device FFI rebuild, Xcode build, install, and launch (`stealth-testnet` by default) |
| [`scripts/pre_publish_checks.sh`](../scripts/pre_publish_checks.sh) | Verifies no stray debug logs, no secrets near logging, and no UI placeholders |
| [`scripts/build-darkirc-ios.sh`](../scripts/build-darkirc-ios.sh) | Optional standalone `darkirc_exec` (not used by default in-process chat) |

Environment variables:

| Variable | Default | Description |
|---|---|---|
| `SCHEME` | `stealth-testnet` | Or `stealth-mainnet` |
| `DEVICE_ID` | first connected iPhone | UDID from `xcrun xctrace list devices` |
| `DERIVED_DATA` | `build/DerivedData` | Xcode derived data path |
| `SIM_ONLY` | `0` | `1` = simulator-only XCFramework slice (omit before device/TestFlight builds) |
| `DEVICE_ONLY` | `0` | `1` = device-only XCFramework slice |
| `IPHONEOS_DEPLOYMENT_TARGET` | `17.0` | Minimum iOS version |

Simulator & device CLI builds:

```bash
# Simulator build
xcodebuild -project stealth.xcodeproj -scheme stealth-testnet \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' \
  -derivedDataPath build/DerivedData -skipMacroValidation build

# Physical device build
xcodebuild -project stealth.xcodeproj -scheme stealth-testnet \
  -destination 'id=<DEVICE_UDID>' \
  -derivedDataPath build/DerivedData -skipMacroValidation -allowProvisioningUpdates build
```

`DarkfiCore` links `SystemConfiguration.framework` (preconfigured in `modules/Package.swift`). If `codesign` hangs in an IDE-embedded shell, run from **Terminal.app** or Xcode.

## Wallet & recovery phrase (22 words)

DarkFi uses a **22-word English recovery phrase** generated and validated in `blackhawk` (`generateDarkfiMnemonic` / `validateDarkfiMnemonic`; restore also accepts 12-word legacy phrases).
- **Create:** Welcome → Create wallet (stored in Keychain) → mandatory backup confirmation (no skip path; relaunch returns to backup if interrupted) → Home.
- **Restore:** Welcome → Restore → enter 22-word phrase (marks backup complete).
- **Settings → Backup your wallet:** Re-displays the stored phrase without resetting onboarding state.

## Chat (DarkIRC) & DAO Hub

In-process DarkIRC via UniFFI (`DarkircEventCallback` → Swift `AsyncStream`; see [`docs/darkirc-ios.md`](darkirc-ios.md)):
- **Transport:** Follows app privacy network — **Nym** (default, clearnet seeds over mixnet with **Continue without Nym** session-only override), **Tor** (onion seeds via in-process Arti), or **Direct**.
- **Public channels:** `#nighthawk` (default), `#dev`, `#media`, `#hackers`, `#memes`, `#philosophy`, `#markets`, `#math`, `#random`, `#lunardao`; per-room drafts persist across room switches.
- **E2E DMs & wallet fusion:** `ChaChaBox` + Double Ratchet (`NHDR1:`), inline `drk:` invoice cards, composer Send/Request/Tip sheet with receipt cards, `NighthawkContactStore` + `DeviceAddressBook` (`nighthawk://contact?...` QR & safety numbers), encrypted offline outbox, connection diagnostics sheet, and clearnet link guard.
- **DAO Hub:** Interactive governance via UniFFI from the **DAO** tab — `list_daos`, `list_proposals`, `get_proposal`, `dao_treasury`, `dao_create`, `dao_import`, `dao_fund`, `dao_export_role`, `dao_propose_transfer`, `dao_vote`, `dao_exec`, plus custom tokens (`token_generate`, `token_mint`, `token_freeze`, `list_mint_authorities`).

## Architecture & UniFFI bridge

- **UI:** SwiftUI + [TCA](https://github.com/pointfreeco/swift-composable-architecture). Tabs: **Chat → Wallet → DEX → DAO → Settings** (opens on Chat). Themes: System (default: Cyberpunk in dark mode, Paper in light mode), Cyberpunk, Stealth, Midnight, Light, Paper; fonts Outfit, DejaVu Sans Mono / Source Sans 3, Source Serif 4 (Paper), IBM Plex Mono.
- **SDK:** `SDKSynchronizerLive` / `WalletHandleManager` wrapping `DarkfiWalletHandle` from `blackhawk.swift`, publishing Combine streams into TCA.

| Piece | Role |
|---|---|
| `../blackhawk/crates/blackhawk` | Shared UniFFI `0.32.2` `staticlib` (`blackhawk.udl`) |
| `modules/Sources/DarkfiCore/blackhawk.swift` | Generated Swift bindings + `blackhawkFFI.h` / `blackhawkFFI.modulemap` |
| `DarkfiCore.xcframework` | SwiftPM binary target (`blackhawkFFI`) linking `libblackhawk.a` |
| `DarkfiWalletHandle` | Wallet sync, transfers, history, tokens, DAO, addresses |
| `start_darkirc` / `start_nym_proxy` / `start_arti_proxy` | In-process chat, Nym mixnet, and Arti Tor daemons |

## Privacy, TLS pinning & UnifOMR

Compute leaf certificate SHA-256 pin:

```bash
openssl x509 -in lightwalletd.crt -outform DER | openssl dgst -sha256 -hex
```

- Xcode / xcconfig: `LIGHTWALLET_TLS_PIN_SHA256 = <64hex>` → `Info.plist` `LightwalletTlsPinSha256` (`LIGHTWALLET_TLS_PIN_PREVIOUS_SHA256` for rotation).
- Runtime override: UserDefaults `lightwallet_tls_pin_sha256`.
- Loopback may omit a pin; remote HTTPS fails closed without one.

| Area | Status | Notes |
|---|---|---|
| No direct `darkfid` | ✅ | Wallet talks only to `darkfi-lightwalletd` |
| Range padding & jitter | ✅ | Power-of-2 buckets (min 1024), ±30% polling jitter |
| TLS pin & cleartext guard | ✅ | Leaf SHA-256; non-loopback `http://` refused |
| Keychain secrets & redaction | ✅ | Keychain wallet pass, seed, PIN, and chat secrets; RAM-only memo keystream; log redaction |
| Reorg & `chain_name` guard | ✅ | Reorg callback, scheme → network binding, `chain_name` verification |
| Opt-in UnifOMR (`unifomr-v2`) | optional | Requires `darkfi-lightwalletd --features unifomr`; `~30 MiB` raw-NTT det-keys, `40 KiB` digests, `FetchPirMessages` |

| Sync mode | Server learns | Server does not learn |
|---|---|---|
| **Trial decrypt (default)** | Padded / gap ranges | Which notes decrypt, spend keys |
| **UnifOMR v2 (opt-in)** | Encrypted digest + PIR window | Notes, spend keys |

## Verification

| Step | Command |
|---|---|
| Rust check | `cd ../blackhawk && cargo check -p blackhawk --features darkirc,nym` |
| FFI + XCFramework | `./scripts/build-darkfi-mobile-ffi-ios.sh` |
| Simulator tests | `xcodebuild test -project stealth.xcodeproj -scheme stealth-testnet -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:stealthTests -skipMacroValidation` |
| SwiftLint | `swiftlint lint --strict` and `swiftlint lint --strict --config .swiftlint_tests.yml stealthTests` |
| Privacy gates | `./scripts/pre_publish_checks.sh` |

## Known issues

1. First P2P/DAG sync for in-process DarkIRC can take several minutes.
2. Arti Tor startup adds ~10–15 s on first enable; rebuild `DarkfiCore.xcframework` after `blackhawk` changes.
3. DRK fiat quotes may show unavailable until pricing endpoints support DRK.
4. Default scheme is `stealth-testnet`; select `stealth-mainnet` for mainnet.
5. `SIM_ONLY=1` omits the device slice — run a full `./scripts/build-darkfi-mobile-ffi-ios.sh` before device/TestFlight builds.
6. DarkIRC over Nym can stall on "waiting for peers" if clearnet seed handshakes fail over mixnet exits; switch to Tor or **Continue without Nym**.
7. git.dark.fi does not publish the Nighthawk DarkFi pin `ad255f5f8` (`nighthawk24/darkfi` `nighthawk-testnet`); its git deps come from GitHub/GitLab/Codeberg mirrors.

## Disclosure policy

Do not disclose vulnerabilities publicly before coordinated disclosure and a fix. Do not exploit vulnerabilities.

Email `nighthawkwallet@protonmail.com` with:
- Short summary of potential impact
- Steps to reproduce / exploit outline
- Optional name for credit, contact details, and PGP fingerprint for encrypted replies

Prefer PGP encryption. PGP fingerprint: `8c07e1261c5d9330287f4ec35aff0fd018b01972`.

## Disclaimers

- Funding/on-ramp and third-party exchange shortcuts were removed; acquire DRK through channels you trust.
- Fiat hints depend on public APIs and may be unavailable.
- Traffic analysis can leak metadata as with other cryptocurrency wallets; accurate chain display depends on the connected `darkfi-lightwalletd` / `darkfid` stack.
