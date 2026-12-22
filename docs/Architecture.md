# Architecture

The app is SwiftUI with [The Composable Architecture](https://github.com/pointfreeco/swift-composable-architecture) (TCA) on top of [Blackhawk](https://github.com/nighthawk-apps/blackhawk), the native library that Android and desktop also use. Blackhawk contains the wallet (DarkFi's `drk`), sync, DAO, DarkIRC, the Bluetooth mesh, Nym and Tor. Keys and proofs stay on the phone.

```mermaid
flowchart TB
    App["stealth (app target)<br/>NighthawkApp.swift"] --> Root["Features/App<br/>root reducer, links, lock"]
    Root --> Home["Features/Home<br/>Chat · Wallet · DEX · DAO · Settings"]
    Root --> Onboarding["Welcome, WalletCreated,<br/>ImportWallet, RecoveryPhraseDisplay"]
    Home --> SDK["Dependencies/SDKSynchronizer<br/>WalletHandleManager"]
    Home --> Bridge["Home/Chat/DarkircBridge"]
    Home --> Calls["Home/Chat/Nh…<br/>calls"]
    SDK --> Core["DarkfiCore<br/>blackhawk.swift"]
    Bridge --> Core
    Core --> FFI[("DarkfiCore.xcframework<br/>libblackhawk")]
    Calls --> RTC[("BlackhawkRtc.xcframework<br/>libblackhawk_rtc")]
    FFI --> LWD["darkfi-lightwalletd → darkfid"]
    FFI --> P2P["DarkIRC peers"]
```

## Code layout

| Folder | Contents |
|---|---|
| `stealth/` | App target: entry point, background refresh, the two `Info.plist` files |
| `modules/Sources/Features` | One folder per screen or flow, each with a reducer and a view |
| `modules/Sources/Dependencies` | Clients that reducers use through `@Dependency`: synchronizer, Keychain, preferences, prices, camera |
| `modules/Sources/Models` | Contacts, settings, PIN store, transactions |
| `modules/Sources/UIComponents`, `Utils`, `Generated` | Shared views, helpers, and SwiftGen output with the translations |
| `modules/Sources/DarkfiCore` | Generated bindings, TLS pins, network route, `Mesh/` |
| `modules/Sources/BlackhawkRtc` | Generated bindings for calls |
| `stealthTests/` | Unit tests |

The schemes `stealth-testnet` and `stealth-mainnet` build the two editions. The network comes from `DarkfiNetwork` in the edition's `Info.plist`.

## Wallet

`WalletHandleManager` owns the single `DarkfiWalletHandle`. `SDKSynchronizerLive` exposes it to reducers as `SDKSynchronizerClient`, and publishes `SynchronizerState` with height, status and balance. `Home` subscribes once and hands the values to its tabs.

The wallet talks only to a [`darkfi-lightwalletd`](https://github.com/nighthawk-apps/darkfi-lightwalletd) server over gRPC, never to `darkfid`. The app checks the network name that the server reports and refuses a server of the other network.

A payment is shown as sent only after lightwalletd confirms that the transaction is in its mempool.

## Chat and calls

[darkirc-ios.md](darkirc-ios.md) covers chat. Calls use `NhCallSignal` for the messages inside the encrypted conversation, and `NhRtcMediaController` for sound and picture.

## The native library

| Item | Value |
|---|---|
| UniFFI | `0.33.0` |
| Definitions | `blackhawk.udl` and `blackhawk_rtc.udl` in Blackhawk |
| Build | `./scripts/build-darkfi-mobile-ffi-ios.sh` and `./scripts/build-blackhawk-rtc-ios.sh`, from a sibling `../blackhawk` checkout |
| Pinned commit | `BLACKHAWK_PIN` in `.github/workflows/ci.yml` |

The XCFrameworks are not in Git; the generated Swift files are. CI builds the pinned Blackhawk commit and fails when the committed Swift files differ. After a change to a `.udl` file, run both scripts and commit the new bindings together with the new pin.

Native calls can take long. Reducers call them from an effect, never on the main thread.

## Storage

| What | Where |
|---|---|
| Recovery phrase, wallet password, PIN hash, contacts and chat keys, relay logins | Keychain, readable only while this phone is unlocked, never in a backup |
| Wallet database and block cache | App folder, encrypted by Blackhawk ([cache-encryption.md](cache-encryption.md)) |
| Messages and unsent messages | AES-GCM files with complete file protection, left out of backups |
| Preferences without secrets | `UserDefaults` |
