# Nighthawk for iOS

<a href="https://apps.apple.com/us/app/nighthawk-wallet/id1524708337" style="display: inline-block; overflow: hidden; border-radius: 13px; width: 220px; height: 73px;"><img src="https://tools.applemediaservices.com/api/badges/download-on-the-app-store/black/en-US" alt="Download Nighthawk on the App Store" style="border-radius: 13px; width: 220px; height: 73px;"></a>

Self-custodial, privacy-focussed **DarkFi** wallet, encrypted chat, and DAO toolkit for iOS by [Nighthawk Apps](https://nighthawkapps.com), built with **SwiftUI + TCA** on top of [`blackhawk`](https://github.com/nighthawk-apps/blackhawk) via UniFFI.

**3.5.01** (`CURRENT_PROJECT_VERSION=30500801`) · `blackhawk` `0.4.15` (proto `4.0.0`) · DarkFi pin `5d4ee050f` · Arti `0.49` · Minimum iOS `17.0`.

**Current status (2026-12-31):** GitHub release [`v3.5.01`](https://github.com/nighthawk-apps/nighthawk-ios-wallet/releases/tag/v3.5.01) is tagged. TestFlight archive for `3.5.01` (`30500801`) is pending Mac GUI upload. This train belongs with Android `3.5.01` and lightwalletd `0.3.29`. The public TestFlight join link is on [nighthawkwallet.com](https://nighthawkwallet.com). DarkFi is still testnet. The DEX tab is a placeholder.

**Security review (2026-12-31):** a local review checked [OWASP MASVS](https://mas.owasp.org/MASVS/) storage, cryptography, authentication, network, platform, code, and privacy controls, plus a git-history secret scan and the pre-publish privacy gates. This is not an OWASP certification.

## Highlights

- **Private transfers, tokens & DAOs:** Shielded-only DarkFi transfers (DRK + custom tokens), 22-word recovery phrase with mandatory backup check, and an interactive **DAO Hub**. The DEX tab is a placeholder.
- **Nym mixnet by default:** Routes wallet sync, broadcast, DarkIRC chat, and SPKI-pinned fiat quotes over in-process **Nym**, with atomic switching to **Arti (Tor)** and a persistent **Disable Direct Connections** lock. Mobile defaults to Nym because phone traffic is short bursts that fit the mixnet quota; Desktop defaults to Tor for longer sessions. Both remain selectable in Settings. Default testnet server: `https://testnet.lightwalletd.com` (leaf SHA-256 `83d425ec954124cfc9e52e4d81068f63a696c817e591cae7361ef8d07f3513b1`).
- **Trial decryption default:** Padded compact-block scanning (`omit_omr_clues`, `1024`-block aligned buckets) with `FlowSyncWaveView` progress; opt-in **UnifOMR v4** (`unifomr-v4`) under Settings → Advanced. Built for busy chains (~31.1 MiB daily session-key upload over Nym or Tor, so quiet chains cost more total traffic than normal sync), returns up to 20 matches per window and pauses visibly on overflow so no funds are missed, and uses a temporary 512-entry clue-key directory (chat contacts can exchange clue keys directly). DarkFi payments are not post-quantum. [`blackhawk`](https://github.com/nighthawk-apps/blackhawk#faster-trial-decryption) includes Zakura's [`zakura-pasta-curves`](https://crates.io/crates/zakura-pasta-curves) curve library and its AArch64 assembly for batched trial decryption, with a self-checked fallback to upstream `pasta_curves`.
- **In-process DarkIRC + BLE mesh:** Encrypted chat with `ChaChaBox` + **Double Ratchet (`NHDR1:`)** DMs, interactive `drk:` invoice cards, Keychain-backed contacts/outbox, and optional offline BLE mesh gossip.
- **Nighthawk ID (`nhid1…`):** A shareable chat name derived from the 22-word seed, separate from spend keys, with a signed contact card.
- **1:1 voice and video (experimental):** Between iOS and Android, version 3.3.04 or newer, while the app is running. Calls are set up inside an encrypted DarkIRC DM, and both phones show a code to compare. Sound and picture are encrypted end to end and go through a TURN relay that you enter, because none is built in. Direct phone-to-phone media is opt-in and shows your IP to the peer. Privacy limits are in the [extended README](docs/readme-extended.md#nighthawk-id-and-calls-privacy).
- **Zero telemetry:** No analytics or crash-reporting SDKs; pre-publish privacy checks and strict SwiftLint enforced.

## Quick start

Requires **macOS + Xcode** (iOS 17+ target), **Rust stable** (`aarch64-apple-ios`, `aarch64-apple-ios-sim`), **SwiftGen**, **SwiftLint**, and sibling `../blackhawk` (cloned with `--recursive`).

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
rustup target add aarch64-apple-ios aarch64-apple-ios-sim

# 1) Build DarkfiCore.xcframework and BlackhawkRtc.xcframework, and regenerate the Swift bindings
./scripts/build-darkfi-mobile-ffi-ios.sh
./scripts/build-blackhawk-rtc-ios.sh
# Faster simulator-only slice: SIM_ONLY=1 ./scripts/build-darkfi-mobile-ffi-ios.sh

# 2) Resolve SwiftPM packages and open Xcode (scheme: stealth-testnet or stealth-mainnet)
xcodebuild -resolvePackageDependencies -project stealth.xcodeproj
open stealth.xcodeproj

# 3) CLI tests, SwiftLint & privacy gates
xcodebuild test -project stealth.xcodeproj -scheme stealth-testnet \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:stealthTests -skipMacroValidation
./scripts/pre_publish_checks.sh
```

Deploy directly to a connected iPhone (run from Terminal.app for Keychain codesign access):

```bash
./scripts/deploy-ios-device.sh
```

## Documentation

- [Extended README](docs/readme-extended.md) — privacy architecture, scripts & env vars, SwiftGen/SwiftLint setup, onboarding/backup flow, DarkIRC & DAO Hub, UniFFI bridge, TLS pinning, sync/OMR matrices, known issues, disclosure policy, and disclaimers
- [All documents](docs/README.md) · [Architecture](docs/Architecture.md) · [Feature catalog](docs/app-features.md) · [DarkIRC on iOS](docs/darkirc-ios.md)
- [UnifOMR v4 specification](https://github.com/nighthawk-apps/darkfi-lightwalletd/blob/main/docs/unifomr-v4.md) · [SwiftLint guide](SWIFTLINT.md) · [Contributing](CONTRIBUTING.md)

## Related projects

[`blackhawk`](https://github.com/nighthawk-apps/blackhawk) · [`darkfi-lightwalletd`](https://github.com/nighthawk-apps/darkfi-lightwalletd) · [`moonshine`](https://github.com/nighthawk-apps/moonshine) · [`nighthawk-desktop`](https://github.com/nighthawk-apps/nighthawk-desktop) · [`nighthawk-android-wallet`](https://github.com/nighthawk-apps/nighthawk-android-wallet)

## Support & license

- Security: `nighthawkwallet@protonmail.com` (PGP: `8c07e1261c5d9330287f4ec35aff0fd018b01972` — see [`SECURITY.md`](SECURITY.md))
- Support: GitHub Issues · [@NighthawkWallet on X](https://x.com/nighthawkwallet)
- License: **MIT** ([`LICENSE`](LICENSE)).
