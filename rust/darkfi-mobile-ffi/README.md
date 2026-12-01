# Blackhawk FFI (iOS)

Canonical FFI crate lives in the standalone [`blackhawk`](https://github.com/nighthawk-apps/blackhawk) repository (`../blackhawk/crates/blackhawk`).

`scripts/build-darkfi-mobile-ffi-ios.sh` delegates to `../blackhawk/scripts/build-ios.sh` to build `modules/Sources/DarkfiCore/DarkfiCore.xcframework` and regenerate Swift UniFFI bindings. Do not duplicate Rust sources here.
