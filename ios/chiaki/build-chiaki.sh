#!/usr/bin/env bash
# Builds Veyra-patched chiaki-ng as ChiakiCore.xcframework (iphoneos + iphonesimulator, arm64).
# Usage: ios/chiaki/build-chiaki.sh <out-dir>
# Runs on macOS with Xcode. Also runs chiaki-ng's own unit tests in a macOS host build.
set -euo pipefail
if [[ $# -ne 1 ]]; then echo "usage: $0 <out-dir>" >&2; exit 2; fi

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
HERE="$ROOT/ios/chiaki"
mkdir -p "$1"; OUT="$(cd "$1" && pwd)"
WORK="$ROOT/ios/build/chiaki-work"
PIN="0e16950165f06e5c3291537c2eeba6e852be7120"
REPO="https://github.com/streetpea/chiaki-ng.git"
VCPKG_TAG="2026.10.16"
IOS_MIN="26.0"
JOBS="$(sysctl -n hw.ncpu 2>/dev/null || echo 4)"

log() { echo "chiaki: $*"; }
# A preset SDKROOT (Codemagic exports the macOS SDK) overrides -isysroot in OpenSSL's
# iOS build and breaks it; every build below selects its own SDK.
if [[ -n "${SDKROOT:-}" ]]; then log "unsetting SDKROOT=$SDKROOT"; unset SDKROOT; fi
xcodebuild -version | head -1 | sed 's/^/chiaki: /'
xcrun --sdk iphoneos --show-sdk-version | sed 's/^/chiaki: iphoneos SDK /'
env | grep -E '^(CC|CXX|CFLAGS|LDFLAGS|SDKROOT|IPHONEOS_DEPLOYMENT_TARGET|DEVELOPER_DIR)=' | sed 's/^/chiaki: env /' || true
rm -rf "$WORK"; mkdir -p "$WORK"

# 1. Source at the pinned commit, with only the submodules the library needs.
log "cloning chiaki-ng at $PIN"
git clone -q --filter=blob:none "$REPO" "$WORK/chiaki"
git -C "$WORK/chiaki" checkout -q "$PIN"
[[ "$(git -C "$WORK/chiaki" rev-parse HEAD)" == "$PIN" ]] || { echo "chiaki: pin mismatch" >&2; exit 1; }
git -C "$WORK/chiaki" submodule update -q --init \
  third-party/nanopb third-party/jerasure third-party/gf-complete third-party/curl test/munit

# 2. Veyra's reviewed patches, in order. Any failure is fatal.
applied=0
for p in $(ls "$ROOT"/scripts/remoteplay/patches/*.patch | sort); do
  git -C "$WORK/chiaki" apply --check "$p"
  git -C "$WORK/chiaki" apply "$p"
  applied=$((applied + 1))
done
[[ $applied -eq 13 ]] || { echo "chiaki: expected 13 patches, applied $applied" >&2; exit 1; }
log "applied $applied patches"

# 3. Host tools: protoc and pkg-config from Homebrew, protobuf for nanopb's generator.
command -v protoc >/dev/null || brew install protobuf
command -v pkg-config >/dev/null || brew install pkgconf
python3 -m pip install -q --user --break-system-packages protobuf grpcio-tools 2>/dev/null \
  || python3 -m pip install -q --user protobuf grpcio-tools
PROTOC="$(command -v protoc)"

# 4. Third-party libraries from a pinned vcpkg, one install tree per triplet.
VCPKG="$WORK/vcpkg"
git clone -q --depth 1 --branch "$VCPKG_TAG" https://github.com/microsoft/vcpkg.git "$VCPKG"
"$VCPKG/bootstrap-vcpkg.sh" -disableMetrics >/dev/null
for t in arm64-osx arm64-ios arm64-ios-simulator; do
  log "vcpkg install for $t"
  "$VCPKG/vcpkg" install --x-manifest-root="$HERE" --x-install-root="$WORK/vcpkg_installed-$t" \
    --overlay-triplets="$HERE/triplets" --triplet="$t" --no-print-usage >"$WORK/vcpkg-$t.log" 2>&1 \
    || { tail -60 "$WORK/vcpkg-$t.log"
         for f in "$VCPKG"/buildtrees/*/*-err.log; do [[ -s "$f" ]] && { echo "== $f"; tail -40 "$f"; }; done
         exit 1; }
done

CHIAKI_FLAGS=(
  -DCMAKE_BUILD_TYPE=Release
  -DCMAKE_POLICY_VERSION_MINIMUM=3.5
  -DCHIAKI_ENABLE_GUI=OFF -DCHIAKI_ENABLE_CLI=OFF -DCHIAKI_ENABLE_ANDROID=OFF
  -DCHIAKI_ENABLE_BOREALIS=OFF -DCHIAKI_ENABLE_SETSU=OFF -DCHIAKI_ENABLE_STEAMDECK_NATIVE=OFF
  -DCHIAKI_ENABLE_STEAM_SHORTCUT=OFF -DCHIAKI_ENABLE_SPEEX=OFF -DCHIAKI_ENABLE_FFMPEG_DECODER=OFF
  -DCHIAKI_ENABLE_PI_DECODER=OFF -DCHIAKI_LIB_ENABLE_OPUS=OFF -DCHIAKI_LIB_ENABLE_MBEDTLS=OFF
  -DCHIAKI_USE_SYSTEM_CURL=OFF -DCHIAKI_USE_SYSTEM_NANOPB=OFF -DCHIAKI_USE_SYSTEM_JERASURE=OFF
  -DCURL_USE_OPENSSL=ON -DCURL_USE_LIBPSL=OFF -DCURL_ZLIB=OFF -DUSE_LIBIDN2=OFF -DUSE_NGHTTP2=OFF
  -DCURL_BROTLI=OFF -DCURL_ZSTD=OFF -DCURL_USE_LIBSSH2=OFF -DCURL_USE_GSSAPI=OFF
  "-DPROTOC=$PROTOC"
)

# configure <triplet> <build-dir> <extra cmake args...>
configure() {
  local triplet="$1" bdir="$2"; shift 2
  local prefix="$WORK/vcpkg_installed-$triplet/$triplet"
  [[ -f "$prefix/lib/libcrypto.a" && -f "$prefix/include/openssl/ssl.h" ]] || {
    echo "chiaki: vcpkg tree for $triplet is incomplete:" >&2
    find "$WORK/vcpkg_installed-$triplet" -maxdepth 3 | head -40 >&2; exit 1; }
  PKG_CONFIG_LIBDIR="$prefix/lib/pkgconfig" PKG_CONFIG_PATH="" \
  cmake -S "$WORK/chiaki" -B "$bdir" -G "Unix Makefiles" "${CHIAKI_FLAGS[@]}" \
    "-DCMAKE_PREFIX_PATH=$prefix" "-DCMAKE_FIND_ROOT_PATH=$prefix" \
    -DCMAKE_FIND_ROOT_PATH_MODE_LIBRARY=BOTH -DCMAKE_FIND_ROOT_PATH_MODE_INCLUDE=BOTH \
    -DCMAKE_FIND_ROOT_PATH_MODE_PACKAGE=BOTH -DCMAKE_FIND_ROOT_PATH_MODE_PROGRAM=NEVER \
    "-DOPENSSL_ROOT_DIR=$prefix" -DOPENSSL_USE_STATIC_LIBS=ON \
    "-DOPENSSL_INCLUDE_DIR=$prefix/include" "-DOPENSSL_CRYPTO_LIBRARY=$prefix/lib/libcrypto.a" \
    "-DOPENSSL_SSL_LIBRARY=$prefix/lib/libssl.a" \
    "-DPKG_CONFIG_EXECUTABLE=$(command -v pkg-config)" \
    "$@" >"$bdir.configure.log" 2>&1 || { tail -60 "$bdir.configure.log"; exit 1; }
}

# 5. macOS host build with chiaki-ng's unit tests.
log "macOS test build"
configure arm64-osx "$WORK/build-osx" -DCHIAKI_ENABLE_TESTS=ON -DCMAKE_OSX_ARCHITECTURES=arm64
PKG_CONFIG_LIBDIR="$WORK/vcpkg_installed-arm64-osx/arm64-osx/lib/pkgconfig" \
  cmake --build "$WORK/build-osx" -j "$JOBS" >"$WORK/build-osx.log" 2>&1 || { tail -60 "$WORK/build-osx.log"; exit 1; }
(cd "$WORK/build-osx" && ctest --output-on-failure)
log "macOS unit tests passed"

# 6 + 7. iOS builds, merged archive and headers per platform.
XCF_ARGS=()
for plat in iphoneos iphonesimulator; do
  triplet=arm64-ios; [[ $plat == iphonesimulator ]] && triplet=arm64-ios-simulator
  bdir="$WORK/build-$plat"
  log "iOS build for $plat"
  configure "$triplet" "$bdir" -DCHIAKI_ENABLE_TESTS=OFF \
    -DCMAKE_SYSTEM_NAME=iOS "-DCMAKE_OSX_SYSROOT=$plat" -DCMAKE_OSX_ARCHITECTURES=arm64 \
    "-DCMAKE_OSX_DEPLOYMENT_TARGET=$IOS_MIN" -DCMAKE_XCODE_ATTRIBUTE_ONLY_ACTIVE_ARCH=NO
  cmake --build "$bdir" --target chiaki-lib -j "$JOBS" >"$bdir.log" 2>&1 || { tail -60 "$bdir.log"; exit 1; }

  stage="$WORK/stage-$plat"; mkdir -p "$stage/Headers"
  prefix="$WORK/vcpkg_installed-$triplet/$triplet/lib"
  libs=()
  while IFS= read -r a; do libs+=("$a"); done < <(find "$bdir" -name '*.a' | sort)
  for l in libssl.a libcrypto.a libjson-c.a libevent_core.a libevent_extra.a libevent_pthreads.a libminiupnpc.a; do
    [[ -f "$prefix/$l" ]] || { echo "chiaki: missing $prefix/$l" >&2; ls "$prefix" >&2; exit 1; }
    libs+=("$prefix/$l")
  done
  printf 'chiaki:   merging %s\n' "${libs[@]##*/}"
  libtool -static -no_warning_for_no_symbols -o "$stage/libChiakiCore.a" "${libs[@]}"
  cp -R "$WORK/chiaki/lib/include/chiaki" "$stage/Headers/chiaki"
  cp "$bdir/lib/include/chiaki/config.h" "$stage/Headers/chiaki/config.h"
  cp "$HERE/ChiakiCore.h" "$HERE/module.modulemap" "$stage/Headers/"
  XCF_ARGS+=(-library "$stage/libChiakiCore.a" -headers "$stage/Headers")
done

rm -rf "$OUT/ChiakiCore.xcframework"
xcodebuild -create-xcframework "${XCF_ARGS[@]}" -output "$OUT/ChiakiCore.xcframework"

# License texts shipped in the app bundle (AGPL-3.0 + OpenSSL exception).
rm -rf "$OUT/Licenses"; mkdir -p "$OUT/Licenses/remoteplay"
cp "$WORK/chiaki/COPYING" "$OUT/Licenses/chiaki-ng-COPYING.txt"
cp -R "$ROOT/licenses/remoteplay/." "$OUT/Licenses/remoteplay/"

log "wrote $OUT/ChiakiCore.xcframework"
