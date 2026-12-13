# AI agents working on Nighthawk

This is the bar for people and coding agents changing Nighthawk. It comes from an independent review of a week of agent commits across `blackhawk`, `darkfi-lightwalletd`, `moonshine`, `nighthawk-android-wallet`, `nighthawk-ios-wallet`, and `nighthawk-desktop`. A change is ready when a second reviewer, who did not write it, can say **pass** and point at the lines.

Host toolchain notes (JDK, NDK, `cargo deny`, proto diff, release steps) live in the maintainer skills `nighthawk-dev-tooling`, `blackhawk`, `darkfi-programmability`, `nighthawk-release`, and `nighthawk-publish`. Read those before a build or a version cut. This file is the product bar.

## Phases

1. **Branch.** Stay on the shipping branch: `blackhawk` and `darkfi-lightwalletd` `main`, Android and iOS `nighthawk-dark`, desktop `main`, moonshine `master`.
2. **Fix.** One defect at a time. Leave the working tree for review. Do not rebuild the iOS XCFramework or Android `.so` in the same change as an app fix; that rebuild follows a `blackhawk` crypto change.
3. **Prove.** The new test must fail on the old code and call the real function. A unit test that builds a partial block and never runs `validate_compact_block` does not prove validation. A TURN test against `NO_AUTH` on localhost does not prove RFC 1929 auth or a `turns:` handshake.
4. **Review.** Someone other than the author reads the diff and returns pass or fail with file and line. The author does not edit during that review. Translation diffs are separate from security diffs.
5. **Lockstep.** A `lightwallet.proto` edit, TLS pin, or `blackhawk` pin is updated in every consumer in the same change. The capability string `unifomr-v2` stays; breaks are gated on proto version `3.0.0`.

## What not to do

These are the failures that review actually rejected.

- **Do not weaken the gate.** Do not raise detekt, ktlint, SwiftLint, clippy, or `deny.toml` limits up to the worst function. Split the function. A blanket `deny.toml` copy from another repo leaves stale advisory ignores.
- **Do not drop a verified field on one path.** Saving a scanned `nighthawk://card?` must keep `signatureVerified`, the NHID, and the ML-KEM key. Settings, scan, and paste behave the same. Changing the key clears the old card's identity. An unsigned `nighthawk://contact?` link imports only a 32-byte DM key.
- **Bound untrusted input before you allocate.** PIR output index, stripe count, clue-bucket size, and ciphertext length have caps. Do not `resize` a vector to a raw `u32`. Reject a duplicate coin and a block hash that disagrees with Round 1.
- **Fail closed on wallet state.** A schema version mismatch, or rows with no `wrap_key`, must not open as an empty wallet and must not mint a new wrap key.
- **Keep the privacy defaults.** Strict UnifOMR does not download compact outputs. Round 2 sends Round 1 `window_end_hash`. Each sub-address registration uses its own Tor circuit when Tor is on. Clearnet and plain UDP TURN require an explicit user setting. A PIN blocks answering a call until unlock. TURN passwords are not stored in `UserDefaults` or `SharedPreferences`.
- **Desktop entitlements.** `com.apple.security.cs.allow-jit` is not on the main app. It belongs only on the miner sidecar.
- **Outbox.** One failed DM does not stop the rest. An id that was already delivered is not queued again.
- **Strings.** Same keys and format specifiers in every locale. Leave `Nighthawk`, `DarkFi`, `UnifOMR v3`, and `NHID` untranslated. Do not call a locale done while its values are still English. The seed-backup confirm control must be visible without hunting for a scroll view that draws no indicator.
- **CI.** Deny warnings on the crate you edited. Run `cargo deny check advisories`. Do not set `-D warnings` in `RUSTFLAGS` for a DarkFi path dependency that you do not own.
- **Secrets and git.** No keys or message text in logs. Do not commit or push unless the person who owns the repo asked.

## Shipping check

Before calling a client change done, the same behavior exists on Android, iOS, and desktop, or the diff says which client does not have that surface. Prebuilt `BlackhawkRtc` binaries are stale if they were built before the `blackhawk` change they are supposed to include. Tags do not move across a protocol break without a version bump.
