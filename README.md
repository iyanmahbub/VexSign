<div align="center">
  <img src="VexSign/Resources/icon.png" alt="VexSign icon" width="96">
  <h1>VexSign</h1>
  <p><b>Import → Inspect → Sign → Install. A self-contained Swift 6 on-device IPA workspace for iPhone and iPad.</b></p>
  <p>
    <a href="https://github.com/iyanmahbub/VexSign/releases/latest"><img alt="Latest Release" src="https://img.shields.io/github/v/release/iyanmahbub/VexSign?style=flat-square&label=Latest%20Release&color=0A7AFF"></a>
    <a href="https://github.com/iyanmahbub/VexSign/blob/main/LICENSE"><img alt="GPL-3.0 License" src="https://img.shields.io/badge/License-GPL--3.0-2563EB?style=flat-square"></a>
    <a href="https://github.com/iyanmahbub/VexSign/actions/workflows/ci.yml"><img alt="CI Status" src="https://img.shields.io/github/actions/workflow/status/iyanmahbub/VexSign/ci.yml?branch=main&style=flat-square&label=CI%20Status"></a>
    <a href="https://github.com/iyanmahbub/VexSign/stargazers"><img alt="GitHub Stars" src="https://img.shields.io/github/stars/iyanmahbub/VexSign?style=flat-square&label=Stars&color=F59E0B"></a>
    <img alt="iOS 17 – 26+" src="https://img.shields.io/badge/iOS-17%20%E2%80%93%2026%2B-111827?style=flat-square&logo=apple">
    <img alt="Swift 6" src="https://img.shields.io/badge/Swift-6-F05138?style=flat-square&logo=swift&logoColor=white">
  </p>
  <p>
    <a href="#download">Download</a> ·
    <a href="#why-vexsign">Why VexSign</a> ·
    <a href="#capabilities">Capabilities</a> ·
    <a href="#architecture">Architecture</a> ·
    <a href="#build--test">Build &amp; Test</a> ·
    <a href="https://iyanmahbub.github.io/VexSign/">Live Website</a>
  </p>
  <img src="VexSign/Resources/brand/hero.svg" alt="VexSign: sign, install, and manage apps on device" width="100%">
</div>

---

**VexSign** combines native Swift 6 concurrency, a C++20 `Zsign` + `OpenSSL` cryptographic core, and a Rust `idevicekit` device bridge into one on-device signing, tweak injection, archive inspection, and repository studio for iPhone and iPad — free, open source, and backed by 90 automated verification gates.

> **Scope & Platform Boundaries:** Installation requires a valid signing identity and a compatible device/provisioning profile. Native Apple ID provisioning and guest-host packaging remain experimental (`not a complete, device-validated Apple ID signer`). Watch, TV, and Vision apps operate as companion surfaces rather than standalone signers, and no tool can bypass Apple's certificate or provisioning enforcement.

## Start here

| Goal | Destination |
| --- | --- |
| Grab the unsigned IPA or subscribe in 1 tap | [Download](#download) |
| Compare VexSign against standard sideloaders | [Why VexSign](#why-vexsign) |
| Explore signing, tweak, repository, and companion tools | [Capabilities](#capabilities) |
| Inspect platform floors, entitlements, and OS limits | [Declared capabilities and their limits](#declared-capabilities-and-their-limits) |
| Review Clean Architecture layers & source layout | [Architecture](#architecture) & [Repository map](#repository-map) |
| Build from source and run the 90-gate suite | [Build & Test](#build--test) |

---

## Download

<p>
  <a href="https://github.com/iyanmahbub/VexSign/releases/latest"><img src="VexSign/Resources/brand/download-ipa.svg" alt="Download IPA" height="44"></a>
  <a href="https://iyanmahbub.github.io/VexSign/"><img src="VexSign/Resources/brand/add-source.svg" alt="Add Source" height="44"></a>
</p>

- **Unsigned Release IPA:** Download `VexSign-unsigned-<tag>.ipa` from [GitHub Releases](https://github.com/iyanmahbub/VexSign/releases/latest) and sign with your `.p12` + `.mobileprovision` or developer certificate (temporary CI workflow artifact retention of 14 days applies to new uploads).
- **1-Tap Source Deep Links:**
  - [**Add to VexSign**](vexsign://source/https://raw.githubusercontent.com/iyanmahbub/VexSign/main/app-repo.json) · [**Add to AltStore**](altstore://source?url=https%3A%2F%2Fraw.githubusercontent.com%2Fiyanmahbub%2FVexSign%2Fmain%2Fapp-repo.json) · [**Add to SideStore**](sidestore://source?url=https%3A%2F%2Fraw.githubusercontent.com%2Fiyanmahbub%2FVexSign%2Fmain%2Fapp-repo.json) · [**Interactive Setup Guide**](https://iyanmahbub.github.io/VexSign/)
- **Direct Source Feed URL:**
  ```text
  https://raw.githubusercontent.com/iyanmahbub/VexSign/main/app-repo.json
  ```

---

## Why VexSign

| Dimension | VexSign | Standard Sideloaders |
| --- | --- | --- |
| **Staging Speed** | `APFS clonefile <0.1s` zero-copy bundle staging before modification | Full multi-gigabyte archive duplication on every sign |
| **Tweak Injection** | `.deb` / `.dylib` / `.framework` / `.appex` via `ElleKit` + Mach-O `arm64` thinning | Basic `.dylib` / `.deb` patching without architecture thinning |
| **Archive Editing** | Built-in **IPA Explorer** (`Info.plist`, hex/file & icon editor) + **1–20 Clone Wizard** | External desktop tools required to inspect or clone bundles |
| **Security** | `ThisDeviceOnly` Keychain vault, Zip-Slip & `cryptid` guards, live Apple OCSP checks | Plain container storage without pre-extraction or revocation checks |
| **Ecosystem** | iOS/iPadOS + Apple Watch, Apple TV, Apple Vision Pro, Control Center & Shortcuts | Single-screen phone utility with no companion or widget surfaces |
| **License** | **100% Free & Open Source (`GPL-3.0`)** — zero ads, zero trackers, zero paywalls | Closed-source builds, ad banners, or paid feature tiers |

---

## Capabilities

### 1. On-Device Signing & Account Provisioning
- **Cryptographic Core:** Native C++20 `Zsign` + `OpenSSL` `.p12` and `.mobileprovision` signing with preflight bundle, team ID, UDID, and nested-extension entitlement reconciliation.
- **Provisioning & Queues:** Attended Apple Account provisioning flows with 2FA/team support, batch signing & install queues, reusable per-app signing presets, auto-sign & **Update All** workflows, and thermal-aware scheduling.
- **Attended Refresh & Self-Heal:** **Keep Originals for Refresh** is off by default; the optional local cache starts at 1.5 GB and evicts least-recently-used originals. In-place refresh requires a later-expiring profile for the same signing identity. Self-Heal reviews a compatible replacement for a revoked signer and saves a separate Library copy without installing it. Apple Account renewal requires an admitted paired install route; OTA handoff is not confirmation.

### 2. Archive, Tweak & Clone Suite
- **Zero-Copy Staging & Binary Guards:** `APFS clonefile` instant staging paired with pre-extraction Zip-Slip path-traversal checks, symlink containment, byte ceilings, and encrypted `cryptid` Mach-O detection.
- **Injection & IPA Explorer:** `.deb`, `.dylib`, `.framework`, `.bundle`, and `.appex` injection with `ElleKit` `@executable_path` / `@rpath` load-command rewriting, Mach-O `arm64` thinning, full **IPA Explorer** (`Info.plist`, hex/file & icon editor), and **1–20 Clone Wizard** with custom bundle IDs and icon badges.

### 3. Multi-Source Discovery & Repository Studio
- **Multi-Format Feeds:** Subscribe to AltStore, SideStore, ESign, and GitHub Release feeds with conditional `ETag` / `Last-Modified` sync, bounded feed validation, and offline catalog snapshots.
- **Catalog & Publishing Studio:** Automatic bundle-ID deduplication across sources, per-app update pinning, source health diagnostics, and built-in **Repository Builder** + OTA manifest/QR exporter.

### 4. Hardware Security, OCSP & Encrypted Backups
- **Keychain & Revocation Vault:** `ThisDeviceOnly` Keychain credential protection, live Apple OCSP certificate revocation checks, `.p12` password recovery helpers, and Anti-Revoke DNS profile generation.
- **LiveContainer Handoff:** Detected LiveContainer and LiveContainer 2 installations can receive an explicitly selected IPA through a temporary loopback transfer. This prepares guest import, not a native installation. The Vault can share a password-protected `.p12` and its matching, authenticated iOS provisioning profile for host setup. See the [device checks](Docs/DeviceTesting/library-maintenance.md).
- **Biometric Lock & Encrypted Archives:** Master Face ID / passcode lock, per-app lock, Hidden Apps Vault with app-switcher privacy blur, `.vexbackup` AES-GCM encrypted archives, and automatic diagnostic log redaction.

### 5. Downloads, LAN Web Manager & Browser Tools
- **Resumable Transfer Engine:** Chunked background-capable downloads with Wi-Fi/charging rules, redirect bounds, and mandatory SHA-256 package verification before export.
- **Authenticated LAN Workspace:** Local `Vapor` HTTPS/WebDAV **Web Manager** with strict `Origin` middleware, constant-time token auth, and browser utilities (**Signer Console**, **Repository Creator/Decoder**, **App Installer**, **Certificate Checker**, **UDID Grabber**).

### 6. iOS 26/27 Platform, Shortcuts & Companion Ecosystem
- **Adaptive Icons & Themes:** Native Liquid Glass app icons (`Light`, `Dark`, `Clear`, `Tinted`) plus 4 App Store-inspired alternate icons (`Store Blue`, `Sky Mint`, `Berry Sunset`, `Obsidian Frost`) with live visual switcher and automatic accent-tint sync.
- **System Surfaces & Companions:** Control Center `ControlWidget`, Dynamic Island Live Activities, Siri & Shortcuts App Intents (`Sign`, `Update All`, `Refresh Sources`, `Check Certificates`, `Cleanup`), scheduled background renewal reminders, opt-in local activity analytics (off by default), Home Screen widgets, and Apple Watch, Apple TV, and Apple Vision Pro companions.

---

## Platform Compatibility & Security Guarantees

| Platform | Deployment Floor | Role |
| --- | --- | --- |
| **iOS** | `17.0 – 26+` | Full on-device signing, tweak injection, IPA Explorer, repository studio & OTA/paired installation |
| **iPadOS** | `17.0 – 26+` | Full multi-column signing workspace, split-view archive inspection & LAN Web Manager |
| **watchOS** | `10.0+` | Companion certificate expiry glance, task monitor & complication widgets |
| **tvOS** | `17.0+` | Companion library status & local-network handoff viewer |
| **visionOS** | `2.0+` | Spatial companion dashboard & signing queue monitor |

## Declared capabilities and their limits

`Config/BuildSettings/iOS/Info.plist` and `Config/Entitlements/iOS/VexSign.entitlements` declare only the permissions needed for local signing, LAN transfer, notifications, and biometric protection:

| Declared Capability | Location | Purpose & Operational Limit |
| --- | --- | --- |
| Background keep-alive (`beginBackgroundTask`) | `VexSign/System/BackgroundTasks/BackgroundTaskManager.swift` | Active signing, download, installation, and Web Manager sessions renew a standard `UIApplication.beginBackgroundTask` assertion and post an expiry warning. No `audio` mode or silent audio session is used; background execution is **best-effort**, and iOS **may still suspend** long tasks and reconcile on return. |
| `UIBackgroundModes`: `download`, `fetch`, `processing` | `Config/BuildSettings/iOS/Info.plist` | Background `URLSession` transfers and `BGTaskScheduler` source refresh/cleanup scheduled at iOS discretion. |
| `UIBackgroundModes`: `remote-notification` | `Config/BuildSettings/iOS/Info.plist` | Notification delivery; never used for silent remote execution. |
| `NSLocalNetworkUsageDescription` & `NSBonjourServices` (`_http._tcp`, `_webdav._tcp`) | `Config/BuildSettings/iOS/Info.plist` | Authenticated LAN Web Manager (`HTTPS` / `WebDAV`) and companion discovery after explicit Local Network permission. |
| `NSFaceIDUsageDescription` | `Config/BuildSettings/iOS/Info.plist` | LocalAuthentication biometrics for Master App Lock and Hidden Apps Vault; biometric data never leaves the Secure Enclave. |
| `NSUserNotificationUsageDescription` | `Config/BuildSettings/iOS/Info.plist` | Documents runtime `UNUserNotificationCenter` prompts for task completion and certificate expiry reminders. |
| `NSAppTransportSecurity` → `NSAllowsLocalNetworking` | `Config/BuildSettings/iOS/Info.plist` | Allows local-subnet connections while enforcing HTTPS on remote repositories (no `NSAllowsArbitraryLoads`). |
| `com.apple.security.application-groups` → `group.com.vexsign.app` | `Config/Entitlements/iOS/VexSign.entitlements` | Shared container synchronizing state across VexSign, widgets, and extensions. |
| `get-task-allow` (`false`) | `Config/Entitlements/iOS/VexSign.entitlements` | Disables debugger attachment in release archives (overridden automatically in Xcode debug builds). |

- **No background installation:** iOS requires `installd` handshakes via the active session; packages cannot complete installation while suspended, and re-signing an installed app requires re-importing and signing its IPA.
- **Transparent Apple profile & hardware rules:** Free Apple ID profiles remain subject to Apple's 7-day expiry and App ID limits; optional [`Services/Cloud/`](Services/Cloud/README.md) requires operator-hosted deployment. Native Apple ID provisioning and guest-host packaging remain **experimental** (`not a complete, device-validated Apple ID signer`).
- **Physical-device acceptance — Pending:** Static architecture, security, localization, and contract gates (`make verify`, 90 gates) pass offline on every commit. Hardware-bound ladders ([`Tools/Audit/device-acceptance.py`](Tools/Audit/device-acceptance.py), [`Docs/DeviceTesting/paired-installation.md`](Docs/DeviceTesting/paired-installation.md), [`Docs/DeviceTesting/bootstrap.md`](Docs/DeviceTesting/bootstrap.md), [`Docs/DeviceTesting/device-capability-matrix.md`](Docs/DeviceTesting/device-capability-matrix.md), and [`Docs/DeviceTesting/real-device-acceptance-2026-11.md`](Docs/DeviceTesting/real-device-acceptance-2026-11.md)) remain **Pending** opt-in self-hosted iPhone runner execution (`VEXSIGN_DEVICE_RUNNER=true`).

---

## Architecture

`VexSign/Features/` communicates with `Storage/`, `Security/`, `Networking/`, and `System/` exclusively through `Sendable` protocol ports in `VexSign/Shared/Protocols/`, composed and injected by `@MainActor @Observable AppContainer`. Full layer invariants are documented in [`Docs/Architecture.md`](Docs/Architecture.md).

```text
  VexSign/Features/*  (Dashboard · Library · Signing · Sources · Downloads · Settings)
          │
          ▼
  VexSign/Shared/Protocols/*  (Sendable Domain & Workflow Ports)
          │
          ▼
  VexSign/App/Composition/AppContainer  (@MainActor Dependency Graph)
          │
          ├──► Storage/     (Core Data · ThisDeviceOnly Keychain · APFS FileSystem)
          ├──► Security/    (Zsign · OpenSSL · Entitlements · OCSP Trust · Archive Guards)
          ├──► Networking/  (HTTPS/ETag Sync · Bounded Resumable URLSession Transfers)
          └──► System/      (DeviceBridge AFC/installd · BGTasks · AppIntents · Haptics)
```

## Repository map

```text
VexSign/
├── VexSign/        # Primary iOS/iPadOS app (App, Features, DesignSystem, Shared, Services,
│                   #   Storage, Networking, Security, System, Resources)
├── Platform/       # Companion targets: WidgetExtension, Watch, TV, and Vision
├── Packages/       # Swift, C++20, and Rust modules (NativeSigning, DeviceBridge, AltSourceKit,
│                   #   NimbleKit, SideSign, Vendor/Zsign, Vendor/OpenSSL)
├── Services/       # Optional self-hosted backends (Cloud signing service, WebManager relay)
├── VexSignTests/   # Unit, integration, security, performance, and XCUITest suites
├── Tools/          # 90-gate repository verifier, release packager, and audit scripts
├── Config/         # Xcode xcconfig settings, Info.plist, and iOS entitlements
└── Docs/           # Architecture baseline, security hardening, and device testing guides
```

---

## Build & Test

```bash
# Clone the repository
git clone https://github.com/iyanmahbub/VexSign.git
cd VexSign

# Validate macOS/Xcode toolchain & resolve pinned Swift packages
make bootstrap

# Open the workspace in Xcode 16.2+
open VexSign.xcworkspace

# Run all 90 portable architecture, security, localization & asset gates
make verify

# Run unit & simulator test suites (macOS/Xcode)
make test
```

### Documentation & Resources

- [**Live Website & Interactive Setup Guide**](https://iyanmahbub.github.io/VexSign/) — Source deep links, overview, and quick setup.
- [`Docs/Architecture.md`](Docs/Architecture.md) — Clean Architecture layer boundaries, `Security` vs `Storage` ownership, and module dependency rules.
- [`CHANGELOG.md`](CHANGELOG.md) — Release history and milestone notes.
- [`SECURITY.md`](SECURITY.md) — Vulnerability disclosure policy and security model.
- [`CONTRIBUTING.md`](CONTRIBUTING.md) & [`CONVENTIONS.md`](CONVENTIONS.md) — Engineering workflow, verification loop, and rebase-only merge policy.

---

## License

Maintained by [**iyanmahbub**](https://github.com/iyanmahbub). Released under the [GNU General Public License v3.0](LICENSE).
