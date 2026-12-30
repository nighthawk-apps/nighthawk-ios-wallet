# Unused

The native library is [Blackhawk](https://github.com/nighthawk-apps/blackhawk). `scripts/build-darkfi-mobile-ffi-ios.sh` builds it from a sibling `../blackhawk` checkout. The app does not build this `rust` folder. `scripts/deploy-ios-device.sh` still runs `cargo clean` in it unless `SKIP_CLEAN=1`.
