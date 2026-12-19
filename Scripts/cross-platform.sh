#!/usr/bin/env bash
# Builds and tests the package for the platforms beyond macOS, iOS and glibc Linux (ADR 0023).
#
#   bash Scripts/cross-platform.sh wasi      # build everything for WASI, run every test target under wasmtime
#   bash Scripts/cross-platform.sh musl      # build everything for static Linux (Musl); the SDK has no Swift Testing
#   bash Scripts/cross-platform.sh android   # build everything, tests included, for Android aarch64 (API 28)
#
# Swift SDKs, wasmtime and the Android NDK are downloaded on first use and checked against pinned SHA-256 sums.
# Downloads go to $CROSS_PLATFORM_CACHE (default .build/cross-platform). Needs curl, tar, xz and unzip.
set -euo pipefail

swift_version=6.4.2
wasm_sdk_sha256=83baca83553f8c443cda7b84800912e6e709c3acd2e7ebf277794ca5836c0da5
static_sdk_sha256=3786b179936d9cc9e266dd506bd1654176358d7b25288e243359f4d17cc4dc5a
android_sdk_sha256=4d6ad63ea74becd58e123ff58b1b48c3be5ec0db0dff0ea5abe37ac007dd3233
wasmtime_version=51.0.1
wasmtime_sha256=8c811009ab8a6eb455848db88de26b4f907fda6369327eb8f836e2c1c05f48f8
ndk_version=r27d
ndk_sha256=601246087a682d1944e1e16dd85bc6e49560fe8b6d61255be2829178c8ed15d9

root=$(cd "$(dirname "$0")/.." && pwd)
cache=${CROSS_PLATFORM_CACHE:-$root/.build/cross-platform}
sdks="$cache/swift-sdks"   # explicit, because containers disagree on $HOME and SwiftPM's home
mkdir -p "$sdks"
cd "$root"

fetch() { # url sha256 file
  if [[ ! -f "$3" ]]; then curl -sSfL --retry 3 -o "$3.part" "$1" && mv "$3.part" "$3"; fi
  echo "$2  $3" | sha256sum -c --quiet -
}

install_sdk() { # name kind sha256
  if swift sdk list --swift-sdks-path "$sdks" | grep -qx "$1"; then return; fi
  local base="https://download.swift.org/swift-$swift_version-release/$2/swift-$swift_version-RELEASE"
  swift sdk install "$base/$1.artifactbundle.tar.gz" --checksum "$3" --swift-sdks-path "$sdks"
}

case "${1:-}" in
wasi)
  sdk="swift-$swift_version-RELEASE_wasm"
  install_sdk "$sdk" wasm-sdk "$wasm_sdk_sha256"
  archive="$cache/wasmtime-v$wasmtime_version-$(uname -m)-linux.tar.xz"
  fetch "https://github.com/bytecodealliance/wasmtime/releases/download/v$wasmtime_version/$(basename "$archive")" \
        "$wasmtime_sha256" "$archive"
  [[ "$(uname -m)" == x86_64 ]] || { echo "the pinned wasmtime checksum is for x86_64" >&2; exit 2; }
  tar -xJf "$archive" -C "$cache"
  wasmtime="$cache/wasmtime-v$wasmtime_version-x86_64-linux/wasmtime"
  build=.build/wasi
  swift build --swift-sdks-path "$sdks" --swift-sdk "$sdk" --build-path "$build" --build-tests --force-resolved-versions
  # Foundation on WASI cannot create directories below a preopen whose parent is hidden, so the
  # whole temporary root is preopened and the tests' scratch directory lives inside it.
  tmp_root=$(cd "${TMPDIR:-/tmp}" && pwd -P)
  scratch=$(mktemp -d "$tmp_root/scc-wasi.XXXXXX")
  trap 'rm -rf "$scratch"' EXIT
  for runner in "$build"/debug/*-test-runner.wasm; do
    runner="$root/$runner"
    echo "== $(basename "$runner")"
    # Bundle.main (Swift-JSON's schema resources) needs an absolute argv0; the 64 MiB stack fits deep schemas.
    "$wasmtime" run -W max-wasm-stack=67108864 --env TMPDIR="$scratch" \
      --dir "$tmp_root::$tmp_root" --dir "$root::$root" --argv0 "$runner" "$runner" --testing-library swift-testing
  done
  ;;
musl)
  install_sdk "swift-$swift_version-RELEASE_static-linux-0.1.0" static-sdk "$static_sdk_sha256"
  swift build --swift-sdks-path "$sdks" --swift-sdk "$(uname -m)-swift-linux-musl" --build-path .build/musl --force-resolved-versions
  ;;
android)
  sdk="swift-$swift_version-RELEASE_android"
  install_sdk "$sdk" android-sdk "$android_sdk_sha256"
  if [[ -z "${ANDROID_NDK_HOME:-}" ]]; then
    zip="$cache/android-ndk-$ndk_version-linux.zip"
    fetch "https://dl.google.com/android/repository/$(basename "$zip")" "$ndk_sha256" "$zip"
    [[ -d "$cache/android-ndk-$ndk_version" ]] || unzip -q "$zip" -d "$cache"
    export ANDROID_NDK_HOME="$cache/android-ndk-$ndk_version"
  fi
  bash "$sdks/$sdk.artifactbundle/swift-android/scripts/setup-android-sdk.sh"
  swift build --swift-sdks-path "$sdks" --swift-sdk aarch64-unknown-linux-android28 --build-path .build/android --build-tests --force-resolved-versions
  ;;
*)
  echo "usage: $0 wasi|musl|android" >&2
  exit 2
  ;;
esac
