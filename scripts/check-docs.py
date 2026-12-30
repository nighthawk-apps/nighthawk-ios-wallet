#!/usr/bin/env python3
"""Fail when the docs disagree with the code.

Checks every tracked Markdown file:

- links to other files in the repository point at something that exists;
- the versions, protocol number and pins in FACTS match the source they come from;
- the phrases in STALE, which describe things that are gone, do not come back.
"""

import os
import pathlib
import re
import subprocess
import sys
import urllib.parse

ROOT = pathlib.Path(__file__).resolve().parent.parent

# Files that describe the past on purpose.
HISTORY = ()
SKIP = ("rust/",)


def read(path, pattern):
    match = re.search(pattern, (ROOT / path).read_text(), re.M)
    if not match:
        sys.exit(f"check-docs: no match for {pattern!r} in {path}")
    return match.group(1)


VERSION = read("stealth.xcodeproj/project.pbxproj", r"MARKETING_VERSION = (.+);")
CODE = read("stealth.xcodeproj/project.pbxproj", r"CURRENT_PROJECT_VERSION = (\d+);")
IOS = read("stealth.xcodeproj/project.pbxproj", r"IPHONEOS_DEPLOYMENT_TARGET = (.+);")
TLS = read("stealth.xcodeproj/project.pbxproj", r'LIGHTWALLET_TLS_PIN_SHA256 = "?([0-9a-f]{64})"?;')
PIN = read("docs/upstream/darkfi-revision.txt", r"\A([0-9a-f]{40})$")

# (what, the value from the project, a pattern whose first group must equal it)
FACTS = [
    ("version", VERSION, r"^\*\*(\d+\.\d+\.\d+)\*\* \("),
    ("version code", CODE, r"CURRENT_PROJECT_VERSION=(\d+)"),
    ("minimum iOS", IOS, r"Minimum iOS `([\d.]+)`"),
    ("minimum iOS", IOS, r"deployment target iOS `([\d.]+)`"),
    ("DarkFi pin", PIN[:9], r"DarkFi (?:pin )?`([0-9a-f]{9})`"),
    ("TLS pin", TLS, r"`([0-9a-f]{64})`"),
]
# The native versions come from the sibling checkout that the build uses.
NATIVE = pathlib.Path(os.environ.get("BLACKHAWK_ROOT", ROOT.parent / "blackhawk"))
if (NATIVE / "Cargo.lock").exists():
    CRATE = read(NATIVE / "crates/blackhawk/Cargo.toml", r'^version = "(.+)"')
    UNIFFI = read(NATIVE / "Cargo.lock", r'name = "uniffi"\nversion = "(.+)"')
    ARTI = read(NATIVE / "Cargo.lock", r'name = "arti-client"\nversion = "(\d+\.\d+)')
    PROTO = read(
        NATIVE / "crates/blackhawk/src/lightwallet_client/types.rs", r'CLIENT_PROTO_VERSION: &str = "(.+)"'
    )
    FACTS += [
        ("Blackhawk version", CRATE, r"[Bb]lackhawk`? (?:\| )?`(0\.\d+\.\d+)`"),
        ("UniFFI version", UNIFFI, r"UniFFI`? (?:\| )?`(\d+\.\d+\.\d+)`"),
        ("Arti version", ARTI, r"Arti`? `(\d+\.\d+)`"),
        ("proto version", PROTO, r"[Pp]roto(?:col)?(?: version)? `(\d+\.\d+\.\d+)`"),
    ]
STALE = [
    (r"UnifOMR v[123]\b", "the protocol is UnifOMR v4"),
    (r"unifomr-v2", "the wire scheme is unifomr-v4"),
    (r"unifomr_mvp_limits\.md", "the UnifOMR v4 spec is docs/unifomr-v4.md"),
    (r"setStrictOmrOnly|strict_omr_only|strictOmrOnly", "the setting is unifomr_v4_enabled / nighthawk.unifOmrV4"),
    (
        r"FetchPirMessages|GetClueKeyBucket|GetUnifOmrDigestFromPool|RegisterOmrClue",
        "removed v3 RPC; UnifOMR v4 uses FetchCompactPir, GetOmrDigest, RegisterOmrSession, and clue directory snapshot",
    ),
    (r"darkfi-mobile-ffi(?!-ios\.sh)|darkfi_mobile_ffi", "the native library is Blackhawk"),
    (r"darkirc_exec|tor-android", "DarkIRC and Tor run inside the app"),
    (r"SQLCipher", "the wallet database is turso with AEGIS-256"),
    (r"[Ss]upplemental trial|gap trial", "UnifOMR never falls back to trial decryption"),
]


def main():
    errors = []
    files = subprocess.run(
        ["git", "-C", ROOT, "ls-files", "--cached", "--others", "--exclude-standard", "*.md"],
        capture_output=True, text=True, check=True,
    ).stdout.split("\n")
    for name in filter(None, files):
        path = ROOT / name
        if name.startswith(SKIP) or not path.exists():
            continue
        text = path.read_text()
        for match in re.finditer(r"\]\(<?([^)\s>]+)>?\)", text):
            target = urllib.parse.unquote(match.group(1).split("#")[0])
            if not target or re.match(r"[a-z]+:", target):
                continue
            if not (path.parent / target).exists():
                errors.append(f"{name}:{line(text, match)}: broken link {match.group(1)}")
        if name in HISTORY:
            continue
        for what, value, pattern in FACTS:
            for match in re.finditer(pattern, text, re.M):
                if match.group(1) != value:
                    errors.append(f"{name}:{line(text, match)}: {what} {match.group(1)}, the code says {value}")
        for pattern, why in STALE:
            for match in re.finditer(pattern, text):
                errors.append(f"{name}:{line(text, match)}: '{match.group(0)}': {why}")
    print("\n".join(errors) if errors else f"check-docs: ok ({VERSION}, DarkFi {PIN[:9]})")
    return 1 if errors else 0


def line(text, match):
    return text.count("\n", 0, match.start()) + 1


if __name__ == "__main__":
    sys.exit(main())
