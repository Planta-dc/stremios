#!/bin/bash
# Fetch the prebuilt libtransmission 2.82 iOS libraries used for torrent
# downloads, then keep only the three iOS 8 slices (armv7, armv7s, arm64).
#
# The binaries come from the open-source iTransmission project. They are
# checked against pinned SHA-256 values before use. This script is a build
# step: the libraries are not stored in the repository.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LIB_DIR="$ROOT/Vendor/libtransmission/lib"
COMMIT="48fdfb0848a6dcb5b90792019b26c95e8c81f000"
BASE="https://raw.githubusercontent.com/gtfunes/itransmission-ios/$COMMIT/libraries/lib"

TOOLCHAIN="${THEOS:-}/toolchain/linux/iphone/bin"
LIPO="$TOOLCHAIN/lipo"
STRIP="$TOOLCHAIN/llvm-strip"
AR_TOOL="$TOOLCHAIN/llvm-ar"
OBJCOPY="$TOOLCHAIN/llvm-objcopy"
if [ ! -x "$LIPO" ]; then LIPO="$(command -v lipo || true)"; fi
if [ ! -x "$STRIP" ]; then STRIP="$(command -v llvm-strip || true)"; fi
if [ ! -x "$AR_TOOL" ]; then AR_TOOL="$(command -v llvm-ar || true)"; fi
if [ ! -x "$OBJCOPY" ]; then OBJCOPY="$(command -v llvm-objcopy || true)"; fi
if [ -z "$LIPO" ]; then
  echo "error: lipo was not found. Install Theos or set THEOS." >&2
  exit 1
fi

sha_for() {
  case "$1" in
    libtransmission) echo 3292b735285fa03abda87a94d174201a7c3a8df2adf4fd7de7960c616006d1d4 ;;
    libevent) echo d1334e39b89a21d5ce67b56e8441379df5d3d1d60678e5ecdf5e93fefaa0de71 ;;
    libevent_core) echo 1847f6aa500afb76b2b061549648aee03557bf5ea10fba445b2a20e31f8be26a ;;
    libevent_extra) echo 10dabe9b20b0f6964274dd0af4ebd78db847b2dd656885f631df18ae71a6d079 ;;
    libevent_pthreads) echo 420b70eb9ccdacce653acb7fc8162b838a4215cc9c55c10f28a487f7f4ee530a ;;
    libcurl) echo a41c63008057c87df212f7ced034073029fbc6d673ddb35d38da53db66e1657d ;;
    libssl) echo 8ae3f0a9dfe566a18c592eab69d1713ecfb66d12fbc7e35e7ae9cc2fc9ad71e9 ;;
    libcrypto) echo 4c78c61126ba82e84e5010867b8ad5fb03644bb53bb8f91c7eab15635660e156 ;;
    libminiupnp) echo cb8ff34c52707e2d7b78647edab2ccb7e1038109af0d6887318976c0f6cfa366 ;;
    libnatpmp) echo c8b644a36c2b0b2552ce010c527ac28c806c739ccef90009d9eebad238c37794 ;;
    libdht) echo 7479cc41a769940560aa402494c830e28762383deb0f35adf3358def21ff5a50 ;;
    libutp) echo 8c9707fb1112ef653f5410bd8723084c278e4e7b2f584709701fdf8fe3308060 ;;
    *) return 1 ;;
  esac
}

mkdir -p "$LIB_DIR"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

for lib in libtransmission libevent libevent_core libevent_extra libevent_pthreads \
           libcurl libssl libcrypto libminiupnp libnatpmp libdht libutp; do
  out="$LIB_DIR/$lib.a"
  if [ -s "$out" ]; then
    continue
  fi
  echo "==> $lib"
  curl -sSL --retry 3 --retry-delay 3 -o "$TMP/$lib.a" "$BASE/$lib.a"
  actual="$(sha256sum "$TMP/$lib.a" | cut -d' ' -f1)"
  expected="$(sha_for "$lib")"
  if [ "$actual" != "$expected" ]; then
    echo "error: checksum mismatch for $lib" >&2
    echo "  expected $expected" >&2
    echo "  actual   $actual" >&2
    exit 1
  fi
  for arch in armv7 armv7s arm64; do
    "$LIPO" -thin "$arch" -output "$TMP/$lib-$arch.a" "$TMP/$lib.a"
  done
  if [ "$lib" = "libcrypto" ]; then
    # The app supplies one MD5 with OpenSSL's context layout
    # (Sources/MSMD5.c). Remove OpenSSL's MD5 objects so they do not clash
    # with MobileVLCKit, which defines the same MD5_* symbols.
    if [ -z "$AR_TOOL" ]; then
      echo "error: llvm-ar was not found (needed to trim libcrypto)." >&2
      exit 1
    fi
    for arch in armv7 armv7s arm64; do
      "$AR_TOOL" d "$TMP/$lib-$arch.a" md5_dgst.o md5_one.o
    done
  fi
  "$LIPO" -create "$TMP/$lib-armv7.a" "$TMP/$lib-armv7s.a" "$TMP/$lib-arm64.a" -output "$out"
  if [ -n "$STRIP" ]; then "$STRIP" -S "$out" 2>/dev/null || true; fi
done

echo "Torrent libraries ready in $LIB_DIR:"
"$LIPO" -info "$LIB_DIR/libtransmission.a"
