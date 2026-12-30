#!/bin/bash
# Pre-publishing checks for iOS Wallet

set -e

echo "Running Pre-Publishing Checks..."

FAILED=0

# 1. Debug log scan (covers both SwiftPM modules and host app target)
echo "[1/5] Checking for debug logs (print, NSLog)..."
# Generated UniFFI glue prints when a callback handle is already gone. It is regenerated from the UDL.
if git grep -qE "(^|[[:space:]])(print|println|debugPrint|NSLog)\(" -- "modules/Sources/" "stealth/" ":!modules/Sources/DarkfiCore/blackhawk.swift"; then
    echo "❌ Found debug logging statements! These must be removed or gated."
    git grep -nE "(^|[[:space:]])(print|println|debugPrint|NSLog)\(" -- "modules/Sources/" "stealth/" ":!modules/Sources/DarkfiCore/blackhawk.swift" || true
    FAILED=1
else
    echo "✅ No stray debug logs found."
fi

# 2. Sensitive terms near logs or telemetry
echo "[2/5] Checking for sensitive terms near logs..."
if git grep -E -C 3 "seed|mnemonic|private key|private_key|spending key|viewing key|secret|password|pin|memo|txid" -- "modules/Sources/" "stealth/" ":!modules/Sources/DarkfiCore/blackhawk.swift" | grep -iE -q "(^|[^a-zA-Z0-9_])(print|println|debugPrint|NSLog|os_log|LoggerProxy\.[a-z]+)\("; then
    echo "❌ Found sensitive terms near logging statements!"
    FAILED=1
else
    echo "✅ No sensitive terms found near logs."
fi

# 3. User-facing placeholder text. Whole words only, so AVFoundation names such
# as sampleRate and CMSampleBuffer do not count as placeholders.
echo "[3/5] Checking for placeholders (TODO, FIXME, dummy, sample)..."
if git grep -qwE "TODO|FIXME|dummy|sample|lorem ipsum" -- "modules/Sources/Features/"; then
    git grep -nwE "TODO|FIXME|dummy|sample|lorem ipsum" -- "modules/Sources/Features/" || true
    echo "❌ Found placeholders in UI feature code!"
    FAILED=1
else
    echo "✅ No placeholders found in UI code."
fi

# 4. Non-production endpoints
echo "[4/5] Checking for non-production endpoints in production config..."
if git grep -qE "localhost|127\.0\.0\.1|staging" -- "modules/Sources/" ":!*Tests*"; then
    echo "⚠️ Found local network endpoints in source code (verify these aren't shipped in release)."
fi

# 5. Names of things that are gone
echo "[5/5] Checking for retired labels..."
if git grep -nE "UnifOMR v[123]|unifomr-v2|darkirc_exec" -- "modules/Sources/" "stealth/"; then
    echo "❌ Found a retired label!"
    FAILED=1
else
    echo "✅ No retired labels found."
fi

if [ $FAILED -eq 1 ]; then
    echo "❌ Pre-publishing checks failed."
    exit 1
else
    echo "🎉 All pre-publishing checks passed!"
    exit 0
fi
