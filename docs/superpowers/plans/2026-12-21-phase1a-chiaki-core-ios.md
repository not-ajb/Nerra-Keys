# Phase 1a: chiaki-ng Core for iOS Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build Veyra's patched chiaki-ng as `ChiakiCore.xcframework` (iPhone device + Apple-silicon simulator) in the free GitHub macOS build, and call it from the Nerra Keys app with tests.

**Architecture:** The pinned chiaki-ng commit Veyra uses is cloned in CI, and Veyra's 13 reviewed patches are applied. The library is then built three times with the same flags: for macOS, to run chiaki's own unit tests; for `iphoneos` arm64; and for `iphonesimulator` arm64. Its third-party dependencies come from vcpkg. The iOS static libraries are merged into one archive per platform and wrapped as an XCFramework with a Clang module map. Swift reaches it through a thin `ChiakiLibrary` wrapper. All of this is cached by a hash of the pin, patches and build script, so it rebuilds only when they change.

**Tech Stack:** chiaki-ng `0e16950165f06e5c3291537c2eeba6e852be7120`, CMake, vcpkg (`arm64-ios`, `arm64-ios-simulator`, `arm64-osx`), OpenSSL, json-c, libevent, miniupnpc, curl (chiaki submodule, WebSockets), nanopb, Jerasure, `xcodebuild -create-xcframework`, Swift 6.

**Spec:** `docs/superpowers/specs/2026-12-21-nerra-keys-ios-roadmap-design.md` (Phase 1). **Depends on:** `docs/superpowers/plans/2026-12-21-phase0-ios-pipeline.md` (complete).

## Global Constraints

- chiaki-ng pin: `0e16950165f06e5c3291537c2eeba6e852be7120` from `https://github.com/streetpea/chiaki-ng.git`, the same as `scripts/remoteplay/dependency-lock.json`. Apply all 13 patches in `scripts/remoteplay/patches/` in filename order. Any patch that fails to apply fails the build.
- Do not modify the Veyra desktop code or the patches. The iOS build reads them as they are.
- iOS deployment target is `26.0`. Device slice: arm64 only. Simulator slice: arm64 only, because the runners are Apple silicon.
- chiaki flags for every build: `CHIAKI_ENABLE_GUI=OFF CHIAKI_ENABLE_CLI=OFF CHIAKI_ENABLE_ANDROID=OFF CHIAKI_ENABLE_BOREALIS=OFF CHIAKI_ENABLE_SETSU=OFF CHIAKI_ENABLE_STEAMDECK_NATIVE=OFF CHIAKI_ENABLE_STEAM_SHORTCUT=OFF CHIAKI_ENABLE_SPEEX=OFF CHIAKI_ENABLE_FFMPEG_DECODER=OFF CHIAKI_ENABLE_PI_DECODER=OFF CHIAKI_LIB_ENABLE_OPUS=OFF CHIAKI_LIB_ENABLE_MBEDTLS=OFF CHIAKI_USE_SYSTEM_CURL=OFF CHIAKI_USE_SYSTEM_NANOPB=OFF CHIAKI_USE_SYSTEM_JERASURE=OFF`. Set `CHIAKI_ENABLE_TESTS=ON` only for the macOS build. Opus stays off because iOS decodes Opus natively (Phase 1c). The remote (holepunch) sources are always compiled. The away-from-home phase uses them later.
- Licenses: chiaki-ng is AGPL-3.0 with the OpenSSL exception. The app bundle must ship chiaki-ng's `COPYING` and Veyra's `licenses/remoteplay/` texts.
- Free: GitHub-hosted `macos-26` runners only, and caching through `actions/cache`.

## Review Focus

1. **A patch that silently doesn't apply:** if a patch is skipped, the PS5 features it fixes (trigger effects, UDP buffer, display guard) quietly regress. Task 1 makes `git apply --check` fatal and asserts that 13 patches were applied.
2. **Stale cache after a patch change:** an edited patch must rebuild the framework. Task 1 builds the cache key from the hash of the pin, `scripts/remoteplay/patches/*`, `ios/chiaki/**` and `ios/chiaki/vcpkg.json`.
3. **Simulator/device slice mix-up:** linking a device slice into simulator tests (or the reverse) fails only at link time. Task 2 checks both slices with `lipo -info` and `xcrun vtool -show-build`, expecting platform `IOS` and `IOSSIMULATOR`.
4. **Missing symbols from merged archives:** the merged archive must contain the dependency symbols as well as chiaki's own. Task 2's tests call into OpenSSL-backed code (`chiaki_random_bytes_crypt`) and nanopb- and Jerasure-backed code paths through public chiaki APIs, so missing objects fail the link.
5. **License texts missing from the shipped IPA:** `check-ipa.sh` is extended in Task 2 to require `Licenses/chiaki-ng-COPYING.txt` in the bundle.

---

### Task 1: Patched chiaki-ng built and tested on macOS, packaged as an XCFramework

**Files:**
- Create: `ios/chiaki/vcpkg.json` (manifest with `openssl`, `json-c`, `libevent`, `miniupnpc`, and a `builtin-baseline`)
- Create: `ios/chiaki/build-chiaki.sh`
- Create: `ios/chiaki/module.modulemap`
- Create: `ios/chiaki/ChiakiCore.h` (umbrella header)
- Modify: `.github/workflows/ios.yml` (new steps before "Generate project")
- Modify: `ios/.gitignore` (add `Vendor/`)

**Interfaces:**
- Produces: `ios/chiaki/build-chiaki.sh <out-dir>`. It writes `<out-dir>/ChiakiCore.xcframework` with slices `ios-arm64` and `ios-arm64-simulator`. Each slice holds `libChiakiCore.a` (chiaki-lib, nanopb, jerasure, gf-complete, curl, OpenSSL libcrypto+libssl, json-c, libevent, miniupnpc merged with `libtool -static`) and `Headers/` (chiaki's `lib/include/chiaki/**`, the generated `chiaki/config.h`, `ChiakiCore.h` and `module.modulemap` declaring `module ChiakiCore { umbrella header "ChiakiCore.h" export * }`).
- Produces: `ChiakiCore.h`, which includes `chiaki/common.h`, `chiaki/log.h`, `chiaki/base64.h`, `chiaki/random.h`, `chiaki/discovery.h`, `chiaki/regist.h`, `chiaki/session.h`, `chiaki/controller.h`, `chiaki/audio.h` and `chiaki/video.h`.
- Produces: CI output `ios/Vendor/ChiakiCore.xcframework`, restored from cache or freshly built, before `xcodegen generate` runs.

- [ ] **Step 1: Write `build-chiaki.sh`** (bash, `set -euo pipefail`). Its stages, in order:
  1. Clone the pin into `$WORK/chiaki`, a scratch directory under `ios/build/chiaki-work`, and init the submodules `third-party/nanopb`, `third-party/jerasure`, `third-party/gf-complete`, `third-party/curl` and `test/munit`. Fail if `git rev-parse HEAD` is not the pin.
  2. For each `scripts/remoteplay/patches/*.patch` in sorted order, run `git apply --check` and then `git apply`. Count the patches applied and fail unless the count is 13. Print `chiaki: applied 13 patches`.
  3. `pip3 install --user protobuf grpcio-tools` for nanopb.
  4. Bootstrap vcpkg from `$VCPKG_INSTALLATION_ROOT` if set, otherwise clone it. Install the manifest for `arm64-osx`, `arm64-ios` and `arm64-ios-simulator`, setting `VCPKG_OSX_DEPLOYMENT_TARGET`/iOS minimum `26.0` through an overlay triplet in `ios/chiaki/triplets/`.
  5. **macOS test build.** Use the vcpkg toolchain, the Global Constraints flags plus `CHIAKI_ENABLE_TESTS=ON`, then `cmake --build` and `ctest --output-on-failure`. Print `chiaki: macOS unit tests passed`.
  6. **iOS builds**, one per platform. Use `-DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSTEM_NAME=…`, `-DCMAKE_OSX_SYSTEM_NAME` set to `iphoneos` or `iphonesimulator` sysroot, `-DCMAKE_OSX_ARCHITECTURES=arm64`, `-DCMAKE_OSX_DEPLOYMENT_TARGET=26.0`, the vcpkg toolchain with `VCPKG_TARGET_TRIPLET` for that platform, `-DCURL_USE_OPENSSL=ON`, and build only the `chiaki-lib` target.
  7. Merge each platform's static libraries with `libtool -static -o libChiakiCore.a …`, stage the headers and module map, and run `xcodebuild -create-xcframework -library … -headers … -library … -headers … -output <out-dir>/ChiakiCore.xcframework`.

- [ ] **Step 2: Add the workflow steps** to `ios.yml`, before "Generate project":
  1. `actions/cache@v4` on `ios/Vendor/ChiakiCore.xcframework`, with key `chiaki-${{ hashFiles('scripts/remoteplay/dependency-lock.json','scripts/remoteplay/patches/**','ios/chiaki/**') }}-xcode26`.
  2. On a cache miss, run `ios/chiaki/build-chiaki.sh ios/Vendor` with `timeout-minutes: 60`.
  3. Run `ls ios/Vendor/ChiakiCore.xcframework/ios-arm64 ios/Vendor/ChiakiCore.xcframework/ios-arm64-simulator`.

  Add `scripts/remoteplay/**` to the workflow `paths` filter.

- [ ] **Step 3: Push and verify the run.**
Run: the Phase 0 `gh api …/actions/runs?branch=<branch>&per_page=1` query until it completes.
Expected: success. The log contains `chiaki: applied 13 patches`, `chiaki: macOS unit tests passed` and `100% tests passed`, and the "ls" step lists both slices. If this step fails, use superpowers:systematic-debugging on the first error. Typical causes are a dependency that vcpkg didn't find, or curl needing `-DCURL_USE_SECTRANSP=OFF`. Make the fix in `build-chiaki.sh` and record it in the ledger as a ruling.

- [ ] **Step 4: Commit**
```bash
git add ios/chiaki ios/.gitignore .github/workflows/ios.yml
git commit -m "Build Veyra-patched chiaki-ng as ChiakiCore.xcframework in CI"
```

### Task 2: Link ChiakiCore into the app and call it from Swift

**Files:**
- Modify: `ios/project.yml` (add `ios/Vendor/ChiakiCore.xcframework` as a dependency of `NerraKeys` with `embed: false`; link `-lc++` is not needed; `OTHER_LDFLAGS: -ObjC` not needed; add `Licenses` folder resource)
- Create: `ios/NerraKeys/Chiaki/ChiakiLibrary.swift`
- Create: `ios/NerraKeysTests/ChiakiLibraryTests.swift`
- Modify: `ios/chiaki/build-chiaki.sh` (copy `COPYING` → `ios/NerraKeys/Resources/Licenses/chiaki-ng-COPYING.txt` at build time, plus `licenses/remoteplay/*` → `Licenses/remoteplay/`)
- Modify: `ios/scripts/check-ipa.sh` (require `Licenses/chiaki-ng-COPYING.txt`; print `lipo -info` / `vtool` not needed here)
- Modify: `.github/workflows/ios.yml` (slice platform check after cache restore)

**Interfaces:**
- Consumes: the `ChiakiCore` module from Task 1.
- Produces, for Phase 1b and 1c:
```swift
enum ChiakiLibrary {
    /// Calls chiaki_lib_init() once; later calls return the first result.
    static func initialize() -> ChiakiErrorCode
    static func errorDescription(_ code: ChiakiErrorCode) -> String   // chiaki_error_string
    static func base64Encode(_ data: Data) -> String                  // chiaki_base64_encode
    static func base64Decode(_ string: String) -> Data?               // chiaki_base64_decode
    static func randomBytes(count: Int) -> Data?                      // chiaki_random_bytes_crypt
}
```

- [ ] **Step 1: Write the failing tests** in `ChiakiLibraryTests.swift`:
```swift
func testInitializeSucceeds() { XCTAssertEqual(ChiakiLibrary.initialize(), CHIAKI_ERR_SUCCESS) }
func testInitializeIsIdempotent() { _ = ChiakiLibrary.initialize(); XCTAssertEqual(ChiakiLibrary.initialize(), CHIAKI_ERR_SUCCESS) }
func testErrorDescription() { XCTAssertEqual(ChiakiLibrary.errorDescription(CHIAKI_ERR_SUCCESS), "Success") }
func testBase64RoundTrip() {
    let d = Data([0x00, 0x01, 0xfe, 0xff, 0x41])
    XCTAssertEqual(ChiakiLibrary.base64Encode(d), "AAH+/0E=")
    XCTAssertEqual(ChiakiLibrary.base64Decode("AAH+/0E="), d)
}
func testBase64DecodeRejectsGarbage() { XCTAssertNil(ChiakiLibrary.base64Decode("@@@")) }
func testRandomBytes() {
    let a = ChiakiLibrary.randomBytes(count: 32), b = ChiakiLibrary.randomBytes(count: 32)
    XCTAssertEqual(a?.count, 32); XCTAssertNotEqual(a, b)
}
```

- [ ] **Step 2: Push the tests without `ChiakiLibrary.swift` and verify they fail.**
Expected: CI fails with `cannot find 'ChiakiLibrary' in scope`.

- [ ] **Step 3: Implement `ChiakiLibrary.swift`** (`import ChiakiCore`). It initializes with `chiaki_lib_init()` behind a `static let` so it runs once. For base64, size the output buffers from `chiaki_base64_encode`/`chiaki_base64_decode` as their headers require. `base64Decode` returns nil on any non-success code.

- [ ] **Step 4: Add license resources and the IPA check.** Copy the license files in `build-chiaki.sh`, add `NerraKeys/Resources/Licenses` to the app's resources in `project.yml`, and make `check-ipa.sh` fail with `Licenses/chiaki-ng-COPYING.txt missing` when it's absent. In `ios.yml`, after the cache step, assert that `xcrun vtool -show-build` on an object from each slice reports `platform IOS` and `platform IOSSIMULATOR`. Use `ar -x` of one member into a temp directory for this.

- [ ] **Step 5: Push and verify.**
Expected: CI succeeds with `Executed 10 tests, with 0 failures` (4 AppInfo + 6 Chiaki), `** TEST SUCCEEDED **`, `check-ipa: OK`, and the IPA artifact uploaded.

- [ ] **Step 6: Commit**
```bash
git add ios/project.yml ios/NerraKeys/Chiaki ios/NerraKeysTests/ChiakiLibraryTests.swift ios/chiaki/build-chiaki.sh ios/scripts/check-ipa.sh .github/workflows/ios.yml
git commit -m "Link ChiakiCore into Nerra Keys and wrap it for Swift"
```
