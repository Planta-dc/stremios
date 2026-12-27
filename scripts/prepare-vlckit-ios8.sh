#!/bin/bash
# Prepare MobileVLCKit 3.1.5 — the newest VideoLAN release that targets iOS 8.0.
# Downloads the official archive, verifies its SHA-256, keeps only the armv7,
# armv7s and arm64 device slices, and copies the headers. MobileVLCKit 3.1.5 is
# a static framework: it is linked into the app, not copied into Frameworks/.
#
# Usage: scripts/prepare-vlckit-ios8.sh [cache-directory]
set -euo pipefail

script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
project_dir=$(CDPATH= cd -- "$script_dir/.." && pwd)
cache_dir=${1:-"$project_dir/.cache/vlckit/ios8"}
framework="$cache_dir/MobileVLCKit.framework"
archive_url="https://download.videolan.org/pub/cocoapods/prod/MobileVLCKit-3.1.5-5b3b1db-c6718efd1a.tar.xz"
archive_sha256="dd8f0480c58b93dced53ec5887fd127e88121b809458f8dd8eafd2f52826f0ea"
archive=${MS_VLCKIT_ARCHIVE:-"$project_dir/.cache/vlckit/MobileVLCKit-3.1.5.tar.xz"}
source_framework=${MS_VLCKIT_SOURCE_FRAMEWORK:-}

fail() { printf 'prepare-vlckit-ios8: %s\n' "$*" >&2; exit 1; }
lipo=$(command -v lipo || true)
[ -n "$lipo" ] || fail 'lipo is missing. Install the Theos iOS toolchain and add it to PATH.'

if [ -f "$framework/MobileVLCKit" ]; then
    archs=$("$lipo" -archs "$framework/MobileVLCKit" 2>/dev/null || true)
    case "$archs" in
        *armv7*armv7s*arm64*|*armv7*arm64*armv7s*) printf 'MobileVLCKit 3.1.5 (iOS 8) already prepared: %s\n' "$framework"; exit 0 ;;
    esac
fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/vlckit-ios8.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$cache_dir"

if [ -n "$source_framework" ]; then
    [ -f "$source_framework/MobileVLCKit" ] || fail "source framework is incomplete: $source_framework"
    src="$source_framework"
else
    if [ ! -f "$archive" ]; then
        mkdir -p "$(dirname -- "$archive")"
        printf 'Downloading MobileVLCKit 3.1.5 (~270 MB)...\n' >&2
        curl -fL --retry 3 --retry-delay 5 -o "$archive.part" "$archive_url" || fail 'download failed'
        mv "$archive.part" "$archive"
    fi
    if command -v sha256sum >/dev/null 2>&1; then
        actual=$(sha256sum "$archive" | awk '{print $1}')
    else
        actual=$(shasum -a 256 "$archive" | awk '{print $1}')
    fi
    [ "$actual" = "$archive_sha256" ] || fail "MobileVLCKit archive checksum differs: $actual"
    printf 'Extracting device framework...\n' >&2
    tar -xJf "$archive" -C "$tmp" MobileVLCKit-binary/MobileVLCKit.framework || fail 'extraction failed'
    src="$tmp/MobileVLCKit-binary/MobileVLCKit.framework"
    [ -f "$src/MobileVLCKit" ] || fail 'archive did not contain MobileVLCKit.framework/MobileVLCKit'
fi

"$lipo" "$src/MobileVLCKit" -thin armv7 -output "$tmp/MobileVLCKit.armv7"
"$lipo" "$src/MobileVLCKit" -thin armv7s -output "$tmp/MobileVLCKit.armv7s"
"$lipo" "$src/MobileVLCKit" -thin arm64 -output "$tmp/MobileVLCKit.arm64"
rm -rf "$framework"
mkdir -p "$framework/Headers"
"$lipo" -create "$tmp/MobileVLCKit.armv7" "$tmp/MobileVLCKit.armv7s" "$tmp/MobileVLCKit.arm64" \
    -output "$framework/MobileVLCKit"
chmod 755 "$framework/MobileVLCKit"
cp "$src"/Headers/*.h "$framework/Headers/"


archs=$("$lipo" -archs "$framework/MobileVLCKit")
printf 'Prepared MobileVLCKit 3.1.5 for iOS 8: %s (%s)\n' "$framework" "$archs"
if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$framework/MobileVLCKit" | awk '{print "Thinned binary SHA-256: " $1}'
else
    shasum -a 256 "$framework/MobileVLCKit" | awk '{print "Thinned binary SHA-256: " $1}'
fi
