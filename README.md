# Nighthawk (DarkFi Edition) for iOS

<a href="https://apps.apple.com/us/app/nighthawk-wallet/id1524708337" style="display: inline-block; overflow: hidden; border-radius: 13px; width: 220px; height: 73px;"><img src="https://tools.applemediaservices.com/api/badges/download-on-the-app-store/black/en-US" alt="Download Nighthawk on the App Store" style="border-radius: 13px; width: 220px; height: 73px;"></a>

Self-custodial, privacy-focussed **DarkFi** wallet, encrypted chat, and DAO toolkit for iOS by [Nighthawk Apps](https://nighthawkapps.com), built with **SwiftUI + TCA** on top of [`blackhawk`](https://github.com/nighthawk-apps/blackhawk) via UniFFI.

**3.2.10** (`CURRENT_PROJECT_VERSION=30200810`) · `blackhawk` `0.4.5` (proto `2.2.0`) · DarkFi pin `ad255f5f8` · Arti `0.48` · Minimum iOS `17.0`.

## Highlights

- **Private transfers, tokens & DAOs:** Shielded-only DarkFi transfers (DRK + custom tokens), 22-word recovery phrase with mandatory backup check, and interactive **DAO Hub** (**Chat · Wallet · DEX · DAO · Settings**).
- **Nym mixnet by default:** Routes wallet sync, broadcast, DarkIRC chat, and SPKI-pinned fiat quotes over in-process **Nym**, with atomic switching to **Arti (Tor)** and a persistent **Disable Direct Connections** lock. Default testnet server: `https://testnet.lightwalletd.com` (leaf SHA-256 `929013608829dd48731021e49e08c09dfe8dbfed1d9022a14d4548799b6b2ff2`).
- **Trial decryption default:** Compact-block scanning (`omit_omr_clues`, `1024`-block aligned buckets) with `FlowSyncWaveView` progress; opt-in **UnifOMR v2 + streaming Batch PIR** under Settings → Advanced. [`blackhawk`](https://github.com/nighthawk-apps/blackhawk#faster-trial-decryption) includes Zakura's [`zakura-pasta-curves`](https://crates.io/crates/zakura-pasta-curves) curve library and its AArch64 assembly for batched trial decryption, with a self-checked fallback to upstream `pasta_curves`.
- **In-process DarkIRC + BLE mesh:** Encrypted chat with `ChaChaBox` + **Double Ratchet (`NHDR1:`)** DMs, interactive `drk:` invoice cards, Keychain-backed contacts/outbox, and optional offline BLE mesh gossip.
- **Experimental (test builds):** **Nighthawk ID (`nhid1…`)** and **1:1 voice and video**. The ID is a shareable chat name derived from the 22-word seed, separate from spend keys. Calls are set up inside an encrypted DarkIRC DM. Audio and video stay encrypted on the phones and use a TURN relay by default. Direct phone-to-phone media is opt-in and shows your IP to the peer. Device media is not verified yet. Privacy limits are in the [extended README](docs/readme-extended.md#nighthawk-id-and-calls-privacy).
- **Zero telemetry:** No analytics or crash-reporting SDKs; pre-publish privacy checks and strict SwiftLint enforced.

## Quick start

Requires **macOS + Xcode** (iOS 17+ target), **Rust stable** (`aarch64-apple-ios`, `aarch64-apple-ios-sim`), **SwiftGen**, **SwiftLint**, and sibling `../blackhawk` (cloned with `--recursive`).

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
rustup target add aarch64-apple-ios aarch64-apple-ios-sim

# 1) Build DarkfiCore.xcframework and regenerate Swift UniFFI bindings
./scripts/build-darkfi-mobile-ffi-ios.sh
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
- [iOS Architecture](docs/Darkfi_iOS_Architecture.md) · [Feature catalog](docs/app-features.md) · [DarkIRC on iOS](docs/darkirc-ios.md)
- [UnifOMR limits](docs/unifomr_mvp_limits.md) · [SwiftLint guide](SWIFTLINT.md) · [Contributing](CONTRIBUTING.md)

## Related projects

[`blackhawk`](../blackhawk) · [`darkfi-lightwalletd`](../darkfi-lightwalletd) · [`moonshine`](../moonshine) · [`nighthawk-desktop`](../nighthawk-desktop) · [`nighthawk-android-wallet`](../nighthawk-android-wallet)

## Support & license

- Security: `nighthawkwallet@protonmail.com` (PGP: `8c07e1261c5d9330287f4ec35aff0fd018b01972` — see [Extended README](docs/readme-extended.md#disclosure-policy))
- Support: GitHub Issues · [@NighthawkWallet on X](https://x.com/nighthawkwallet)
- License: **MIT** ([`LICENSE`](LICENSE)).
