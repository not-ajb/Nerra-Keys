# Nerra Keys for iPhone: design and roadmap

Date: 2026-12-21 · Owner: Arren Naguit · Status: draft for approval

## Intent

Nerra Keys is a personal PlayStation Remote Play app for iPhone. Arren plays
PS5 games on an **iPhone 17 Pro Max (iOS 27.3)**. The app beats Sony's own
PS Remote Play app in two ways: it is tuned for the **lowest possible input
lag**, and when the stream can only deliver 30 fps it uses the iPhone's own
GPU to **generate frames up to 60 fps**.

It is for personal use. Distribution must cost nothing.

## Goals

1. Stream a PS5 to the iPhone at native 60 fps with the least input lag
   possible.
2. Play with a Bluetooth controller (DualSense first), a mobile clip-on
   controller, or on-screen touch controls with haptic feedback.
3. When the stream runs at 30 fps, interpolate it to 60 fps on-device.
4. Build in the cloud and install on the iPhone with **no paid accounts and
   no Mac required**.

## Non-goals

- Apple App Store, TestFlight, or any paid Apple Developer Program use.
- Frame generation above 60 fps (no 120 Hz target).
- Porting Veyra's desktop features (DLSS/XeSS/FSR upscaling, capture cards,
  subtitles, virtual camera, Qt/QML interface).
- Android. It may come after this roadmap, not inside it.
- Playing away from home (cellular or other networks). This roadmap covers
  the home network (LAN) only; remote play over the internet is a later phase.
- Public distribution or support for other users.

## Anti-goals (a failure even if it works)

- Any added input lag while the stream is healthy at 60 fps. Frame
  generation must be fully off, with no buffering, in that case.
- Sony branding: no "PS Remote Play" name, PlayStation logos or Sony icons.

## Constraints

- **Licensing.** Veyra is GPL-3.0-only; chiaki-ng is AGPL-3.0 with an
  OpenSSL exception. The repo stays public and open source under those
  licenses. Because there is no App Store release, there is no store-terms
  conflict.
- **No Mac.** Arren works on Windows. All iOS builds run on GitHub Actions
  macOS runners, which are free for public repos (not-ajb/Nerra-Keys is
  public).
- **Free Apple ID signing via SideStore.** Apps expire after 7 days and are
  refreshed on-device. There is a limit of 3 active sideloaded apps and 10
  App IDs per week. Only entitlements available to free accounts can be
  used. The app needs none beyond local network access and game controllers.
- **No broadcast discovery.** iOS only allows UDP broadcast and multicast
  with Apple's multicast entitlement, which a free Apple ID can't get. The app
  finds the console by its IP address, which Arren types in once (unicast
  discovery needs only the Local Network permission) *(Claude's call)*.
- **Remote Play frame rate** is negotiated at session start (30 or 60 fps).
  The stream can also drop below that under network congestion.

## Approaches considered

| Approach | Trade-off | Outcome |
|---|---|---|
| Port Veyra (Qt/C++) to iOS | Its GPU pipeline is Windows-only (DirectX, CUDA, NVIDIA/AMD/Intel SDKs); Qt on iOS adds weight and lag | Rejected |
| Native Swift app + **chiaki-ng** C library | Reuses a proven protocol stack and Veyra's chiaki patches; AGPL is fine for personal open-source use | **Chosen** |
| Own Remote Play protocol in Swift | Only needed to escape AGPL for the App Store, which is now out of scope | Rejected |

Frame generation:

| Approach | Trade-off | Outcome |
|---|---|---|
| **VideoToolbox low-latency frame interpolation** (`VTFrameProcessor` + `VTLowLatencyFrameInterpolationConfiguration`, iOS 26+) | Built for live video and uses Apple's tuned models; it is a black box | **Chosen, validated by a spike** |
| MetalFX frame interpolation | Needs depth and motion vectors from a game renderer, which a video stream doesn't have | Rejected |
| Custom Metal optical-flow interpolation | Full control, but weeks of R&D | Fallback only if the spike fails |
| Predict and extrapolate frames | Zero wait, but more artifacts and custom R&D | Rejected (Arren chose to interpolate only at 30 fps) |

Distribution: TestFlight and the App Store were dropped because they need the
$99/yr program. The chosen route is **unsigned IPA from GitHub Actions,
installed with SideStore**.

## Decided by Arren

- iPhone first, personal use, completely free.
- Lowest input lag is the top priority.
- Stream native 60 fps whenever possible. Frame generation only turns on
  when the stream is at 30 fps, and it generates up to 60.
- No TestFlight, no App Store.
- Home network first; playing on other networks comes later.

## Architecture

```
PS5 ──(Remote Play: chiaki-ng)──► Session layer (C, XCFramework)
                                    │ video (H.264/HEVC)  │ audio (Opus)
                                    ▼                     ▼
                          VideoToolbox decode       AVAudioEngine
                                    │
                      ┌─ 60 fps: present directly ─┐
                      └─ 30 fps: VT interpolation ─┤
                                                   ▼
                                     Metal layer, display-linked
Controller (GameController.framework) ──► chiaki input ──► PS5
```

- `ios/` holds a new Xcode project (SwiftUI shell, Metal presentation). The
  Veyra desktop code stays in the tree, untouched, so upstream merges stay
  possible.
- chiaki-ng is built for `arm64-apple-ios` as an XCFramework. Veyra's patches
  in `scripts/remoteplay/patches/` are applied, along with its dependencies
  (OpenSSL, Opus, nanopb, json-c, miniupnpc), using the pinned commit
  Veyra already uses. FFmpeg is not needed because decoding is done with
  VideoToolbox.

## Roadmap

Each phase ends with something Arren can install and try.

**Phase 0: Pipeline and install path**
- Add the `ios/` Xcode project with a placeholder screen.
- Add a GitHub Actions workflow on `macos-latest` that builds an unsigned
  IPA and uploads it as an artifact and a GitHub Release asset.
- One-time setup: install SideStore on the iPhone from the Windows PC and
  sign in with a free Apple ID.
- Milestone: the placeholder app opens on the iPhone.

**Phase 1: See the PS5** (three plans: 1a chiaki-ng core for iOS, 1b console
connection, 1c video and audio)
- chiaki-ng XCFramework with Veyra's patches; Swift bridge.
- PSN sign-in to get the account ID (ported from Veyra's `PsnService`),
  console discovery, PIN registration, saved console profile.
- Session start; VideoToolbox HEVC/H.264 decode; Metal presentation; Opus
  audio.
- Milestone: watch the PS5 home screen on the phone at 60 fps.

**Phase 2: Play**
- Bluetooth controllers through GameController: DualSense and Xbox, with
  rumble, plus adaptive triggers where iOS allows them.
- Mobile clip-on controllers (Backbone, Razer Kishi, GameSir and other MFi or
  USB-C pads) through the same GameController path, with button-layout
  mapping and the PS button sending to the console.
- On-screen touch controls: a full DualSense layout (sticks, face buttons,
  D-pad, L1/L2/R1/R2, Options/Create, touchpad area) drawn over the stream,
  with Core Haptics feedback on every press. They hide automatically when a
  physical controller connects. Layout and opacity can be adjusted.
- Session settings: resolution (720p/1080p), frame rate (30/60), bitrate.
  SDR only; HDR (10-bit HEVC, EDR presentation) is deferred until after
  Phase 5 *(Claude's call: keeps decode, presentation and the Phase 4 spike
  to one 8-bit path)*.
- Milestone: a full play session with each input type: DualSense, a
  clip-on controller, and touch controls.

**Phase 3: Lowest lag**
- Instrument latency: input-to-photon estimate, decode time, present time,
  frame drops.
- Low-latency decode (`kVTDecompressionPropertyKey_RealTime`, no
  reordering), immediate present on a display-linked Metal layer locked to
  60 Hz, minimal jitter buffer, audio that never holds back video.
- Milestone: the in-app overlay shows receive-to-present time (packet
  arrival through decode to on-screen) at or under 25 ms on the 99th percentile on
  home 5 GHz Wi-Fi at 1080p60. A side-by-side check against Sony's app (a
  240 fps slow-motion recording of a button press, using a second camera)
  is optional *(Claude's call: the in-app number is the exit criterion
  because Arren can measure it alone)*.

**Phase 4: Frame generation at 30 fps**
- Spike first: run VT low-latency interpolation at 1080p on the iPhone 17 Pro
  Max and measure cost per frame. Pass if it adds ≤ 1 source frame (33 ms) of
  delay and stays under 8 ms of GPU time per generated frame.
- Turn it on when the session is negotiated at 30 fps, or when the
  measured incoming rate stays below 40 fps for 1 s. Turn it off as soon as
  the rate is back above 55 fps for 1 s *(thresholds are Claude's call;
  tune them during testing)*.
- A settings toggle to force it off; an on-screen indicator when it's active.
- If the spike fails, build the custom Metal optical-flow fallback.
- Milestone: a 30 fps session that looks like 60 fps on the phone.

**Phase 5: Everyday use**
- A SideStore source (`apps.json` in the repo) so new releases show up in
  SideStore automatically; tagged releases trigger the IPA build.
- App icon and name (Nerra Keys, no Sony marks), README for the iOS app,
  updated NOTICE.
- Milestone: Arren updates and refreshes the app entirely from the phone.

**Later: Away from home**
- PSN-assisted connection over the internet (chiaki-ng holepunch path, which
  Veyra's patches 0006 through 0011 touch), cellular permission, and an adaptive
  jitter buffer tuned separately from the home-network profile.

## Left to the builder

- Exact Swift/C bridging style, project layout inside `ios/`, and UI design.
- How dependencies are cross-compiled (CMake toolchain vs. prebuilt).
- Testing approach per phase (unit tests for the bridge and frame-rate
  detector; on-device checks for streaming).
