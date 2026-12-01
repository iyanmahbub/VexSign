<div align="center">
  <img src="VexSign/Resources/icon.png" alt="VexSign icon" width="96">
  <h1>VexSign</h1>
  <p><b>Import → Inspect → Sign → Install. One on-device IPA workspace.</b></p>
  <p>
    <a href="https://github.com/iyanmahbub/VexSign/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/iyanmahbub/VexSign?label=latest%20release"></a>
    <a href="https://github.com/iyanmahbub/VexSign/blob/main/LICENSE"><img alt="GPL-3.0 license" src="https://img.shields.io/badge/license-GPL--3.0-blue.svg"></a>
    <a href="https://github.com/iyanmahbub/VexSign/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/iyanmahbub/VexSign/actions/workflows/ci.yml/badge.svg"></a>
  </p>
  <p><a href="#download">Download</a> · <a href="#architecture">Architecture</a> · <a href="#build--test">Build &amp; Test</a> · <a href="CHANGELOG.md">Changelog</a></p>
  <img src="VexSign/Resources/brand/hero.svg" alt="VexSign: sign, install, and manage apps on device" width="100%">
</div>

VexSign v1.0.0 is an original, self-contained Swift 6 / C++20 / Rust workspace for on-device IPA signing, archive inspection, repository discovery, and local installation on iPhone and iPad.

> **Know the limits:** installation requires a valid signing identity and a compatible device/profile. Native Apple ID provisioning and guest-host packaging are experimental (not a complete, device-validated Apple ID signer). TV, Watch and Vision apps are **companions**, not standalone signers. No tool can bypass Apple's certificate or provisioning rules.

## Start here

| I want to… | Go to |
| --- | --- |
| Install VexSign | [Download](#download) |
| Understand the architecture | [Architecture](#architecture) |
| Build & run checks | [Build & Test](#build--test) |

## Download

[![Download IPA](VexSign/Resources/brand/download-ipa.svg)](https://github.com/iyanmahbub/VexSign/releases/latest)
[![Add Source](VexSign/Resources/brand/add-source.svg)](vexsign://source/https://raw.githubusercontent.com/iyanmahbub/VexSign/main/app-repo.json)

- **Unsigned Release IPA:** `VexSign-unsigned-<version>.ipa` from [Releases](https://github.com/iyanmahbub/VexSign/releases/latest) (sign with your own identity; temporary CI artifact retention of 14 days applies to new uploads).

- **Direct Repository Feed:** `https://raw.githubusercontent.com/iyanmahbub/VexSign/main/app-repo.json`
- **1-Tap Source Links:** [VexSign](vexsign://source/https://raw.githubusercontent.com/iyanmahbub/VexSign/main/app-repo.json) · [AltStore](altstore://source?url=https%3A%2F%2Fraw.githubusercontent.com%2Fiyanmahbub%2FVexSign%2Fmain%2Fapp-repo.json) · [SideStore](sidestore://source?url=https%3A%2F%2Fraw.githubusercontent.com%2Fiyanmahbub%2FVexSign%2Fmain%2Fapp-repo.json)

## Core Capabilities

- **On-Device Signing (`Zsign` + `OpenSSL`):** Local `.p12` + `.mobileprovision` signing with preflight entitlement validation, extension compatibility checks, and APFS zero-copy staging.
- **Archive & Tweak Tooling:** Streaming IPA extraction with path-traversal/symlink guards, `.dylib`/`.deb`/`.framework` injection, Mach-O thinning, and Clone Wizard.
- **Repository Discovery:** AltStore-compatible feeds, conditional ETag/Last-Modified sync, offline catalog snapshots, and source health diagnostics.
- **iOS 26/27 Adaptive Platform:** Light, Dark, Tinted, and Clear Liquid Glass app icons, plus Control Center `ControlWidget` quick triggers.

## Architecture

`VexSign/Features/` communicates with `Storage/`, `Security/`, and `Networking/` exclusively through `Sendable` protocol ports in `VexSign/Shared/Protocols/`, injected by `@MainActor @Observable AppContainer`. See [`Docs/Architecture.md`](Docs/Architecture.md) for the full dependency graph.

## Repository map

- `VexSign/` — iOS app source (`App`, `Features`, `DesignSystem`, `Shared`, `Services`, `Storage`, `Networking`, `Security`, `System`, `Resources`)
- `Platform/` — Watch, TV, Vision, and Widget extensions
- `Packages/` — Swift packages and C++/Rust signing engines (`Zsign`, `OpenSSL`, `idevicekit`)
- `Tools/` — Validation, build, audit, and release tooling

```bash
git clone https://github.com/iyanmahbub/VexSign.git
cd VexSign
make bootstrap
open VexSign.xcworkspace
make verify
```

## Declared capabilities and their limits

`Info.plist` and the entitlements ask iOS for the capabilities below. Each one is a
promise to the user and, for a distributed build, to App Review.

| Declared | Where | What it actually buys, and its limit |
|---|---|---|
| Background keep-alive | `VexSign/System/BackgroundTasks/BackgroundTaskManager.swift` | An in-flight install, download, signing or Web Manager session renews a `UIApplication.beginBackgroundTask` assertion and posts an expiration notice. **No audio session is activated and no `audio` mode is declared.** iOS may still suspend the app at its own discretion; long operations are best-effort while backgrounded and reconcile on return. |
| `UIBackgroundModes: download`, `fetch`, `processing` | `Config/BuildSettings/iOS/Info.plist` | Standard background `URLSession` and `BGTaskScheduler` work. iOS decides when refresh/processing runs; the automation UI says so rather than promising a schedule. |
| `UIBackgroundModes: remote-notification` | same | Notification delivery, not silent remote execution. |
| `NSLocalNetworkUsageDescription`, `NSBonjourServices` (`_http._tcp`, `_webdav._tcp`) | same | The in-app Web Manager and companion discovery on the LAN. A locked or backgrounded phone may suspend the server unless the keep-alive above holds, and the user must grant the Local Network permission. |
| `NSFaceIDUsageDescription` | same | App Lock. No biometric data leaves the device. |
| `NSUserNotificationUsageDescription` | same | Not a key iOS reads — notifications ask for permission at runtime. Declared so this section accounts for everything in `Info.plist`. |
| `NSAppTransportSecurity → NSAllowsLocalNetworking` | same | Only local-network cleartext is permitted. There is **no** `NSAllowsArbitraryLoads`; remote sources must be HTTPS. |
| `com.apple.security.application-groups` → `group.com.vexsign.app` | `Config/Entitlements/iOS/VexSign.entitlements` | Shared container for the app, widget and extensions. |
| `get-task-allow = false` | same | Correct for distribution; a debug build overrides this. |

### What VexSign cannot do, on any device

- **No background installation.** Installation is driven by `installd` through the
  device connection while the app is running.
- **No automatic re-signing of an already-installed app.** Re-signing requires
  importing and signing a package again.
- **No JIT installation, no sandbox escape, no signature bypass.** Anything in this
  space that requires private APIs is out of scope.
- **Free Apple ID accounts expire.** A profile from a free account lasts about seven
  days and allows a small number of app IDs; VexSign surfaces expiry rather than
  working around it.
- **Cloud signing is not a bundled feature.** `Services/Cloud/` needs its own
  deployment and a signing engine the operator supplies.
- **App Review applies to external testers.** Internal TestFlight testers do not
  require review; external testers do.

### Workflow behavior

- **Interrupted verified transfers** appear in Downloads after relaunch. A saved
  system resume blob permits a resume attempt; otherwise Retry starts over.
  The recovered package is offered for export only after its SHA-256 matches.
- **Encrypted Metadata Backup** exports source URLs, portable signing flags and
  app records. Opening one requires passphrase confirmation and shows an
  authenticated preview; the metadata screen does not apply changes.
- **Import actions follow the saved signing state.** The Get/import button now says
  Add to Library, Sign or Sign & Install according to auto-sign and the saved
  install option. An Apple Account identity still opens the attended review instead
  of substituting a stored certificate.
- **Combined repository news** merges every source, removes duplicate identifiers and
  shows the newest bounded set. It is no longer limited to the first source.
- **Paired AFC / `installd` installation** is present in code but stays behind the
  inventory-bridge and exact-installed-version gates. A pairing file or an active
  VPN does not unlock it, and it is tracked as `needsDevice` in Feature Status.
  The paired-installation ladder in [`Docs/DeviceTesting/paired-installation.md`](Docs/DeviceTesting/paired-installation.md)
  defines route/pairing, artifact validation, request acknowledgement, exact
  installed-app evidence and launch as separate observations; it does not enable
  the bridge or become a runtime recorder by itself.
- **Local activity analytics are opt-in and off by default.** No new counts are
  stored while off, and stored counts never leave the device. Turning the toggle off
  gives the same no-analytics behaviour as a build without the counters.
- **Computer-free bootstrap** is an acceptance path, not a claim. The local report
  binds a human observation to one exact IPA SHA-256; nothing is advertised as
  device-verified until that report passes. The guided flow in Installation →
  Tunnel & Pairing records pairing, device, account, signing and installation
  evidence through one `BootstrapJourney`; see the
  [computer-free bootstrap acceptance procedure](Docs/DeviceTesting/bootstrap.md). iOS 27+ with an
  available on-device RPPairing host is the only computer-free route; earlier
  supported releases still need a pairing file and are not a computer-free pass.

### Distribution risks a beta must accept explicitly

1. **Background execution is best-effort.** The app no longer declares `audio` to
   extend non-audio work. `BackgroundTaskManager` renews a normal background task
   assertion and posts an expiration notice, but iOS may still suspend an operation;
   the caller reconciles when the app returns.
2. **Repository fetch policy is shared, not identical.** `SourceFeedLoader` now caps
   size and checks the feed structure on the add-source path, matching the policy
   `RepositorySyncEngine` applies. The sync engine still adds ETag caching and a
   last-known-good snapshot; that extra behaviour remains specific to background sync.
3. **Web Manager TLS is locally issued.** Browsers and companion devices must trust
   the device CA separately; the in-app flow says so.

### Evidence status

CI validation runs in `.github/workflows/ci.yml`; its reports distinguish
portable gates, simulator evidence and skipped device jobs.

| Evidence | Status |
|---|---|
| Linux gates (`quick_check`, `Tools/`) | Pass locally and in CI's `quick` job; these read source and never compile Swift |
| iOS build and simulator tests | **Unverified here.** No Swift/Xcode toolchain was available locally. The last merged validation run (PR #282) had a failed `build` job and a failed simulator-test job, so it is not evidence of a green native build. |
| XCUITest interactions (`VexSignTests/UITests/`) | **Unverified here.** A separate `VexSignUITests` target, scheme and `ui-tests` CI job exist, but no simulator run has been observed. Screenshots are attached to each test and uploaded with the `xcresult`; an install is never claimed from a simulator tap. |
| Physical-device acceptance | **Pending.** [`Tools/Audit/device-acceptance.py`](Tools/Audit/device-acceptance.py) covers 12 baseline checks plus optional native-handoff, nine computer-free bootstrap/renewal, eight Apple Account lifecycle and eight paired-installation cases; its Python tests validate report structure only. [`Tools/Audit/feature-acceptance.py`](Tools/Audit/feature-acceptance.py) adds one bound case for each registered feature. [`Docs/DeviceTesting/device-capability-matrix.md`](Docs/DeviceTesting/device-capability-matrix.md) lists every capability with its prerequisites and honest verification label. No device result has been observed. |

A physical run is opt-in and uses a self-hosted iPhone runner. Set
`VEXSIGN_DEVICE_RUNNER=true`, `VEXSIGN_DEVICE_UDID`, `VEXSIGN_DEVICE_IPA` (a
development-signed IPA for that UDID) and the `VEXSIGN_DEVICE_SIGNING_IDENTITY`
secret. `VEXSIGN_DEVICE_RUN_TESTS=true` runs native tests on the device;
`VEXSIGN_DEVICE_RUN_UI_TESTS=true` also runs the hardware-only XCUITests and
requires `VEXSIGN_TEST_IPA_PATH` and `VEXSIGN_TEST_INVALID_IPA_PATH` fixtures.
The runner preflights the IPA's commit, platform, bundle, team, profile expiry
and device UDID before `devicectl` sees it. XCUITests skip with an explicit
reason on a simulator or without the opt-in; a skip is never a pass. See
[`Docs/DeviceTesting/real-device-acceptance-2026-11.md`](Docs/DeviceTesting/real-device-acceptance-2026-11.md)
for the exact acceptance steps and evidence boundaries.


### Evidence status

CI validation runs in `.github/workflows/ci.yml`; its reports distinguish
portable gates, simulator evidence and skipped device jobs.

| Evidence | Status |
|---|---|
| Linux gates (`quick_check`, `Tools/`) | Pass locally and in CI's `quick` job; these read source and never compile Swift |
| iOS build and simulator tests | **Unverified here.** No Swift/Xcode toolchain was available locally. The last merged validation run (PR #282) had a failed `build` job and a failed simulator-test job, so it is not evidence of a green native build. |
| XCUITest interactions (`VexSignTests/UITests/`) | **Unverified here.** A separate `VexSignUITests` target, scheme and `ui-tests` CI job exist, but no simulator run has been observed. Screenshots are attached to each test and uploaded with the `xcresult`; an install is never claimed from a simulator tap. |
| Physical-device acceptance | **Pending.** [`Tools/Audit/device-acceptance.py`](Tools/Audit/device-acceptance.py) covers 12 baseline checks plus optional native-handoff, nine computer-free bootstrap/renewal, eight Apple Account lifecycle and eight paired-installation cases; its Python tests validate report structure only. [`Tools/Audit/feature-acceptance.py`](Tools/Audit/feature-acceptance.py) adds one bound case for each registered feature. [`Docs/DeviceTesting/device-capability-matrix.md`](Docs/DeviceTesting/device-capability-matrix.md) lists every capability with its prerequisites and honest verification label. No device result has been observed. |

A physical run is opt-in and uses a self-hosted iPhone runner. Set
`VEXSIGN_DEVICE_RUNNER=true`, `VEXSIGN_DEVICE_UDID`, `VEXSIGN_DEVICE_IPA` (a
development-signed IPA for that UDID) and the `VEXSIGN_DEVICE_SIGNING_IDENTITY`
secret. `VEXSIGN_DEVICE_RUN_TESTS=true` runs native tests on the device;
`VEXSIGN_DEVICE_RUN_UI_TESTS=true` also runs the hardware-only XCUITests and
requires `VEXSIGN_TEST_IPA_PATH` and `VEXSIGN_TEST_INVALID_IPA_PATH` fixtures.
The runner preflights the IPA's commit, platform, bundle, team, profile expiry
and device UDID before `devicectl` sees it. XCUITests skip with an explicit
reason on a simulator or without the opt-in; a skip is never a pass. See
[`Docs/DeviceTesting/real-device-acceptance-2026-11.md`](Docs/DeviceTesting/real-device-acceptance-2026-11.md)
for the exact acceptance steps and evidence boundaries.


## License

Maintained by **iyanmahbub**. Released under the [GPL-3.0 License](LICENSE).
