#!/usr/bin/env bash
# Builds isolated blackhawk-rtc-ffi for iOS. Implementation lives in blackhawk.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WALLET_ROOT="$(cd "$HERE/.." && pwd)"
export WALLET_ROOT
exec "${BLACKHAWK_SCRIPTS:-$WALLET_ROOT/../blackhawk/scripts}/build-ios-rtc.sh"
