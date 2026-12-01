<div align="center">
  <img src="VexSign/Resources/icon.png" alt="VexSign icon" width="96">
  <h1>VexSign v1.0.0</h1>
  <p><b>Import → inspect → sign → install. One on-device IPA workspace.</b></p>
  <p>
    <a href="https://github.com/raynmahbub/VexSign/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/raynmahbub/VexSign"></a>
    <a href="https://github.com/raynmahbub/VexSign/blob/main/LICENSE"><img alt="GPL-3.0 license" src="https://img.shields.io/badge/license-GPL--3.0-blue"></a>
    <a href="https://github.com/raynmahbub/VexSign/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/raynmahbub/VexSign/actions/workflows/ci.yml/badge.svg"></a>
  </p>
  <p><a href="#download">Download</a> · <a href="#features">Features</a> · <a href="#build--test">Build</a> · <a href="Docs/Architecture.md">Architecture</a> · <a href="CONTRIBUTING.md">Contributing</a></p>
  <img src="VexSign/Resources/brand/hero.svg" alt="VexSign: sign, install, and manage apps on device" width="100%">
</div>

Authored and maintained by [raynmahbub](https://github.com/raynmahbub). VexSign
combines local IPA signing, app management, repository discovery and inspection
tools in a native SwiftUI app for iPhone and iPad. Signing happens on the device
with the bundled Zsign engine; optional companion and cloud paths are separate,
opt-in flows.

> **Know the limits:** installation requires a valid signing identity and a
> compatible device/profile. Native Apple ID provisioning and guest-host
> packaging are experimental. TV, Watch and Vision apps are **companions**, not
> standalone signers. No tool can bypass Apple's certificate or provisioning rules.

## Start here

| I want to… | Go to |
| --- | --- |
| Install VexSign | [Download](#download) |
| Explore what it does | [Features](#features) · [Capabilities and limits](#declared-capabilities-and-their-limits) |
| See the new identity and controls | [Liquid Glass identity](#liquid-glass-identity-and-controls) |
| Build or run checks | [Build & test](#build--test) |
| Understand the codebase | [System architecture](#system-architecture) · [Repository map](#repository-map) · [Architecture](Docs/Architecture.md) |
| Contribute | [Contributing](CONTRIBUTING.md) · [Conventions](CONVENTIONS.md) |

## Liquid Glass identity and controls

The app ships the iOS 26/27 adaptive icon in four tuned appearances — **Light**
(frosted crystal-silver glass with a luminous sapphire shield), **Dark**
(obsidian with a cyan-blue rim-lit shield), **Clear** and **Tinted**
(alpha-channeled luminance glyph layers that render cleanly on the Home Screen's
Clear Glass and tinted modes). Three alternate icons — Dark, Clear and Violet —
are registered in `Info.plist` and selectable in Settings → App Icon, beside the
classic set.

Control Center and Lock Screen gain quick controls (iOS 18+): **Refresh
Expiring Apps** queues the renewal-candidate refresh the app applies on
activation, and **Open VexSign Signer** brings the signer forward. Both ride the
existing App Intents infrastructure and the same 8 KiB app-group payload budget
as the Live Activity controls.

## Features

Every capability listed here has an implementation in this repository. The
verification column is deliberately conservative: presence in source is not a
device pass.

| Area | What ships | Verification |
| --- | --- | --- |
| Signing & installation | On-device IPA signing with the bundled Zsign engine, preflight binary audits before any install, batch queues, reusable profiles and presets, entitlement management | Unit + integration coverage; device ladder pending |
| Customization & IPA tools | ElleKit tweak injection (`.dylib`/`.deb`/`.framework`/`.bundle`/`.appex`), tweak management, Mach-O thinning, IPA Explorer and modification tools | Unit + integration coverage |
| Sources, discovery & updates | AltStore-compatible repositories through AltSourceKit (including encrypted ESign feeds), GitHub release sources and self-hosted feeds, update tracking and combined news | Parser and policy suites |
| Repository Builder | Repository projects, JSON import/export, entry validation and link probes, OTA manifests, installation links and QR codes | Unit coverage |
| Downloads & transfer | Background downloads with Live Activities and Dynamic Island, Wi-Fi/charging conditions, loopback HTTPS OTA install and tunnel transport through the Web Manager | Policy + relay contracts |
| Certificates & security | Hardware Keychain vault (`ThisDeviceOnly`), certificate and profile management with status monitoring, Certificate Dashboard, local trust/OCSP checks, device-generated signing identities | Security policy suites |
| Automation, cleanup & backup | Scheduled automation, Siri & Shortcuts (App Intents), Home Screen widgets, Control Center controls, automatic post-install cleanup, encrypted `.vexbackup` archives | Unit + integration coverage |
| Companion platforms | Apple TV (tvOS 17+), Apple Vision Pro (visionOS 2+), Apple Watch (watchOS 10+) mirror certificate health, library and updates | Companion contracts |
| Web tools | Signer Console, Repository Creator/Decoder, App Installer, Certificate Status Checker, UDID Grabber under `/tools` of the self-hosted Web Manager | Service contract suite |
| Native workspace | APFS zero-copy workspaces (`clonefile(2)` staging), SwiftUI navigation, seven appearances, Dynamic Type/VoiceOver/Reduce Motion support, configurable launch tab and tab order | Layout + accessibility baselines |

Developer-facing surfaces beyond the everyday workflow, with their own caveats:

- **Native account provisioning:** experimental Apple-account authentication,
  two-factor/team selection, certificate/App ID/profile provisioning and
  receipt-bound handoff into the ordinary certificate store. Apple's documented
  Personal Team limits (10 App IDs and 3 devices for 7 days, 3 apps per device,
  seven-day profiles) are enforced from Apple-observed preflight counts with a
  fail-closed check before any portal mutation; renewal stays attended and
  manual. See [`Docs/DeviceTesting/apple-account.md`](Docs/DeviceTesting/apple-account.md)
  for the device acceptance ladder. Despite the wired lifecycle, this is
  **not a complete, device-validated Apple ID signer** and no in-process Apple
  Account CMS signer is claimed until the separate promotion evidence passes.
- **Unified signing identities:** one read-only projection over the certificate
  store and Keychain vault, with explicit provenance, compatibility and lifecycle
  policy. Imported PKCS#12/profile pairs and the Zsign engine remain the only
  native signing path. No paid provider API is claimed; see
  [`Docs/Signing/paid-certificate-providers.md`](Docs/Signing/paid-certificate-providers.md).
- **Guest-host packaging:** a separately built LiveContainer/SideStore prototype
  with pinned inputs; not the normal VexSign IPA.
- **Python backend** (`Services/WebManager/API/`): premium key validation, device
  binding, recovery, gated feeds, admin key management and IPA catalog endpoints.
- **Native cloud bridge + cloud-signing infrastructure** (`Services/Cloud/`):
  endpoint/token configuration with client methods for remote signing jobs, and a
  separate TypeScript/Fastify API with JWT authorization, PostgreSQL,
  Redis/BullMQ queues, private S3 storage, worker contracts, webhook retries and
  OTA endpoints. **Cloud signing is not a turnkey feature:** no signing engine or
  sandbox launcher is bundled. It requires infrastructure, a signer integration
  and end-to-end validation. See [`Services/Cloud/README.md`](Services/Cloud/README.md).

Vendored dependencies and their licences are pinned in
[`Packages/Vendor/manifest.json`](Packages/Vendor/manifest.json).

## System architecture

Ten synchronized source roots under `VexSign/` compile into the app target.
Features depend on `Shared/` (models and protocol ports) and `DesignSystem/`
only; every collaborator reaches a feature as an injected port, and composition
happens once in `App/Composition`. The full rules live in
[`Docs/Architecture.md`](Docs/Architecture.md) and [`CONTRIBUTING.md`](CONTRIBUTING.md).

```text
                          ┌───────────────────────────────────────┐
        user ───────────▶ │ App/  lifecycle · navigation · composition │
                          └──────────────────┬────────────────────┘
                                             │ injects ports once
                          ┌──────────────────▼────────────────────┐
                          │ Features/  screens · view models · use     │
                          │            cases (one folder per feature)  │
                          └───────┬─────────────────────────┬─────┘
                                  │ domain contracts        │ UI components
                  ┌───────────────▼──────────────┐  ┌───────▼─────────┐
                  │ Shared/  Models · Protocols  │  │ DesignSystem/        │
                  │        Errors · Localization │  │ Components · Styles  │
                  └───────────────▲──────────────┘  └─────────┬──────────┘
                                  │ implement the ports (never imported by
                                  │ a feature; composed in App/Composition)
   ┌────────────┬─────────────────┴───────┬───────────────┬────────────┐
   │ Services/  │ Storage/                │ Networking/    │ Security/      │ System/
   │ workflows, │ Database · Keychain ·   │ HTTP · API ·   │ certificates,  │ OS and
   │ signing,   │ FileSystem ·            │ Downloads ·    │ crypto, codes  │ device
   │ install    │ Repositories            │ Auth · Monitor │ signing, trust │ adapters
   └────────────┴─────────────────────────┴────────────────┴──────────────┘

   Platform/  tvOS · visionOS · watchOS · widget companions (status mirrors)
   Packages/  AltSourceKit · NimbleKit · NativeSigning · SideSign · DeviceBridge · Vendor/
   Services/  WebManager (Python) · Cloud (TypeScript) · Integrations  (deployed separately)
   VexSignTests/  unit · integration · security · performance · UITests
   Tools/  validation gates · audit · build · release
```

Security invariants that every change must preserve:

- **APFS clonefile staging** — IPA copies use `clonefile(2)` zero-copy on APFS
  with a streaming fallback; see `VexSign/Security/CodeSigning/APFSWorkspaceStorage.swift`.
- **Zip-Slip defence** — every archive extraction validates the resolved
  destination against the extraction root: no absolute paths, no `..` traversal,
  no symlink escapes, no unbounded expansion
  (`VexSign/Security/ArchiveValidation/ArchiveSafetyValidator.swift`).
- **Keychain `ThisDeviceOnly`** — credentials live in the Keychain with
  hardware-bound, device-only accessibility; never in `UserDefaults`, plists,
  logs or a bundled database.
- **`DiagnosticRedactor`** — logs and diagnostic exports redact secrets, tokens,
  profile contents and identifiers before they can leave the device.

## Download

Download an IPA or add the VexSign source to a compatible signer:

[![Download IPA](VexSign/Resources/brand/download-ipa.svg)](https://github.com/raynmahbub/VexSign/releases/latest)
[![Add Source](VexSign/Resources/brand/add-source.svg)](https://celloserenity.github.io/altdirect/?url=https%3A%2F%2Fraw.githubusercontent.com%2Fraynmahbub%2FVexSign%2Fmain%2Fapp-repo.json)

- **Stable:** the download button opens the latest stable release; choose its
  IPA asset.
- **Nightly:** browse [all releases](https://github.com/raynmahbub/VexSign/releases)
  for dated pre-releases.
- **Temporary CI build:** open
  [CI runs](https://github.com/raynmahbub/VexSign/actions/workflows/ci.yml),
  select a completed full run and download its **`VexSign-unsigned-…`** artifact.
  GitHub sign-in may be required to download artifacts. The artifact contains
  the Debug IPA, commit/version metadata and SHA-256 checksums, expires after
  **14 days**, and is not a public release. Check the build **and** test jobs;
  an available artifact alone does not mean all tests passed. Quick-only or
  failed-build runs do not produce an IPA. Artifact retention applies to new uploads;
  older runs keep whatever retention they were given.
- **Self-hosted Safari install:** distributors with an eligible pre-signed IPA
  can generate a first-install site from the signing screen.

The **Add Source** button uses a third-party link helper. If it cannot open your
signer, paste the source URL below manually.

#### Add the VexSign source directly

Already using a compatible signer? Open one of these links to add the stable
VexSign feed:

- [Add to VexSign](vexsign://source/https://raw.githubusercontent.com/raynmahbub/VexSign/main/app-repo.json)
- [Add to AltStore](altstore://source?url=https%3A%2F%2Fraw.githubusercontent.com%2Fraynmahbub%2FVexSign%2Fmain%2Fapp-repo.json)
- [Add to SideStore](sidestore://source?url=https%3A%2F%2Fraw.githubusercontent.com%2Fraynmahbub%2FVexSign%2Fmain%2Fapp-repo.json)

If a link does not open your app, copy the stable source URL shown below and add
it manually.

### Start signing

An unsigned IPA cannot install itself; account setup inside VexSign starts only
after an eligible copy of VexSign is already installed. Download an **unsigned
IPA** from [Releases](https://github.com/raynmahbub/VexSign/releases) and sign it
with an existing sideloading tool/identity. Existing VexSign users can sign an
update in-app. Stable source URL:

```text
https://raw.githubusercontent.com/raynmahbub/VexSign/main/app-repo.json
```

Read the [Web Manager contract](Tools/Validation/security-validation/evidence/service-contracts.md)
before enabling those flows.

## Declared capabilities and their limits

`Info.plist` and the entitlements ask iOS for the capabilities below. Each one is
a promise to the user and, for a distributed build, to App Review.

| Declared | Where | What it actually buys, and its limit |
|---|---|---|
| Background keep-alive | `VexSign/System/BackgroundTasks/BackgroundTaskManager.swift` | An in-flight install, download, signing or Web Manager session renews one background task assertion and posts an expiration notice; it is best-effort and iOS may still suspend the app at its own discretion. |
| `UIBackgroundModes: download`, `fetch`, `processing` | `Config/BuildSettings/iOS/Info.plist` | Standard background `URLSession` and `BGTaskScheduler` work: finishing transfers, opportunistic refreshes and maintenance passes. |
| `UIBackgroundModes: remote-notification` | same | Notification delivery, not silent remote execution. |
| `NSLocalNetworkUsageDescription`, `NSBonjourServices` (`_http._tcp`, `_webdav._tcp`) | same | The in-app Web Manager and companion discovery on the LAN. Bonjour advertises the WebDAV and HTTP service types only. |
| `NSFaceIDUsageDescription` | same | App Lock. No biometric data leaves the device. |
| `NSUserNotificationUsageDescription` | same | Not a key iOS reads — notifications ask for permission at runtime. Declared so this section accounts for every requested key. |
| `NSAppTransportSecurity → NSAllowsLocalNetworking` | same | Only local-network cleartext is permitted. There is **no** `NSAllowsArbitraryLoads`; remote traffic is HTTPS-only. |
| `com.apple.security.application-groups` → `group.com.vexsign.app` | `Config/Entitlements/iOS/VexSign.entitlements` | Shared container for the app, widgets and companions: the widget payloads and one-shot control mailbox live here. |
| `get-task-allow = false` | same | Correct for distribution; a debug build overrides this. |

### What VexSign cannot do, on any device

- **No background installation.** Installation is driven by `installd` through
  the device connection while the app is running.
- **No automatic re-signing of an already-installed app.** Re-signing requires
  importing and signing a package again.
- **No JIT installation, no sandbox escape, no signature bypass.** Anything in
  this space that requires private APIs is out of scope.
- **Free Apple ID accounts expire.** A profile from a free account lasts about
  seven days and allows a small number of app IDs; VexSign surfaces expiry
  rather than working around it.
- **Cloud signing is not a bundled feature.** `Services/Cloud/` needs its own
  deployment and a signing engine the operator supplies.
- **App Review applies to external testers.** Internal TestFlight testers do not
  require review; external testers do.

### Workflow behavior and risks a beta must accept

- **Background execution is best-effort.** `BackgroundTaskManager` renews a
  normal background task assertion and posts an expiration notice, but iOS may
  still suspend an operation; the caller reconciles when the app returns.
- **Interrupted verified transfers** appear in Downloads after relaunch. A saved
  system resume blob permits a resume attempt; otherwise Retry starts over. The
  recovered package is offered for export only after its SHA-256 matches.
- **Repository fetch policy is shared.** `SourceFeedLoader` caps size and checks
  the feed structure on the add-source path, matching the policy
  `RepositorySyncEngine` applies; the sync engine adds ETag caching and a
  last-known-good snapshot on top for background sync.
- **Encrypted Metadata Backup** exports source URLs, portable signing flags and
  app records. Opening one requires passphrase confirmation and shows an
  authenticated preview; the metadata screen does not apply changes.
- **Import actions follow the saved signing state.** The Get/import button says
  Add to Library, Sign or Sign & Install according to auto-sign and the saved
  install option. An Apple Account identity still opens the attended review
  instead of substituting a stored certificate.
- **Combined repository news** merges every source, removes duplicate
  identifiers and shows the newest bounded set.
- **Paired AFC / `installd` installation** is present in code but stays behind
  the inventory-bridge and exact-installed-version gates; it is tracked as
  `needsDevice` in Feature Status. The paired-installation ladder in
  [`Docs/DeviceTesting/paired-installation.md`](Docs/DeviceTesting/paired-installation.md)
  defines route/pairing, artifact validation, request acknowledgement, exact
  installed-app evidence and launch as separate observations.
- **Local activity analytics are opt-in and off by default.** No new counts are
  stored while off, and stored counts never leave the device.
- **Computer-free bootstrap** is an acceptance path, not a claim. The local
  report binds a human observation to one exact IPA SHA-256; nothing is
  advertised as device-verified until that report passes. The guided flow in
  Installation → Tunnel & Pairing records pairing, device, account, signing and
  installation evidence through one `BootstrapJourney`; see the
  [computer-free bootstrap acceptance procedure](Docs/DeviceTesting/bootstrap.md).
  iOS 27+ with an available on-device RPPairing host is the only computer-free
  route; earlier supported releases still need a pairing file.
- **Web Manager TLS is locally issued.** Browsers and companion devices must
  trust the device CA separately; the in-app flow says so.

### Evidence status

CI validation runs in `.github/workflows/ci.yml`; its reports distinguish
portable gates, simulator evidence and skipped device jobs.

| Evidence | Status |
|---|---|
| Portable gates (`make verify`, `Tools/`) | Pass locally and in CI's `quick` job; these read source and never compile Swift |
| iOS build and simulator tests | Run in CI's `build` and simulator jobs on macOS runners; they are the first place a type error or simulator failure shows. |
| XCUITest interactions (`VexSignTests/UITests/`) | A separate `VexSignUITests` target, scheme and `ui-tests` CI job exist. Screenshots are attached to each run; they are simulator evidence. |
| Physical-device acceptance | **Pending.** [`Tools/Audit/device-acceptance.py`](Tools/Audit/device-acceptance.py) covers 12 baseline checks plus optional native handoff ladders. |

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
for the exact acceptance procedure and evidence boundaries.

## Build & test

Use macOS and an Xcode with the SDK required by the current branch (the app uses
iOS 26 SDK APIs; the minimum deployment target is iOS 17.0, and newer APIs are
behind availability checks). `make bootstrap` validates your environment and
resolves packages.

```bash
git clone https://github.com/raynmahbub/VexSign.git
cd VexSign
make bootstrap            # validate environment, resolve packages
open VexSign.xcworkspace  # VexSign scheme; choose your development team
make                      # unsigned packages/VexSign-<version>.ipa
make verify               # portable checks; no Xcode required
make test                 # iPhone simulator tests (macOS/Xcode)
make test-ui              # simulator XCUITest interactions and screenshots
make help                 # all supported entry points
```

The `Makefile` is the supported entry point; `make help` lists every target.
`make verify` is also the pre-push gate (`.githooks/pre-push` runs it together
with `git diff --check`, `.githooks/pre-commit` runs the fast subset, and
`.githooks/commit-msg` checks the commit title); install the hooks once with
`make hooks`.

By default the paid macOS jobs in CI run only on a public repository. A trusted
private repository can accept the billed minutes by setting the repository
variable `VEXSIGN_PRIVATE_MACOS_VALIDATION=true`; otherwise those jobs are
skipped and the `quick` job says so in its summary. A skip is not build evidence.

> **Build note.** Two rules decide whether the project compiles. No
> folder-synchronized root may sit inside another one — a nested root is claimed
> by more than one target, which yields `Unable to find module dependency` and
> `Multiple commands produce .../PrivacyInfo.xcprivacy`. And every first-party
> source root must be named by some target's synchronized groups: a root no
> target lists is never compiled, so the types it holds go missing. The iOS
> target therefore synchronizes the ten roots under `VexSign/` (`App`,
> `Features`, `Shared`, `Storage`, `Networking`, `System`, `Security`,
> `DesignSystem`, `Services`, `Resources`), while each companion synchronizes its
> own folder in `Platform/` plus the specific files it shares with the app.
> `check_project_wiring.py` enforces both rules before Xcode runs.

## Repository map

One app source tree, separate companion targets, and explicit homes for tooling
and deployable services. Start with [the architecture guide](Docs/Architecture.md)
for dependency rules and ownership.

```text
VexSign/
├── VexSign/                 iOS app source and bundled resources
│   ├── App/                 Lifecycle, navigation and dependency composition
│   ├── Features/            Feature screens, view models and use cases
│   ├── DesignSystem/        Reusable UI and visual styles
│   ├── Shared/              Common models, contracts and utilities
│   ├── Services/            App workflow orchestration
│   ├── Storage/             Persistence and secret-storage implementations
│   ├── Networking/          Transport and API clients
│   ├── Security/            Signing, validation and trust policies
│   ├── System/              OS and device adapters
│   └── Resources/           Assets, localization and templates
├── Platform/                Watch, TV, Vision and widget targets
├── Packages/                Swift packages and vendored dependencies
├── Services/                Separately deployed backends and integrations
├── VexSignTests/            App tests and shared test support
│   └── UITests/             XCUITest source root (VexSignUITests target)
├── Tools/                   Validation, build, audit and release tools
├── Config/                  Build and signing configuration
├── Docs/                    Architecture, development and operations guides
├── VexSign.xcodeproj/       Xcode project
├── VexSign.xcworkspace/     Preferred Xcode entry point
└── Makefile                 Supported build and verification commands
```

**Root feed alias:** `app-repo.json` remains published at the root. Edit its
canonical file at `VexSign/Resources/Templates/app-repo.json` and run
`python3 Tools/Validation/repository-validation/sync_repo_aliases.py --write`.
The icon lives at `VexSign/Resources/icon.png`, the repository list at
`VexSign/Resources/Templates/repos.json`, and the Render blueprint at
`Services/WebManager/Configuration/render.yaml`. Configure external tools to use
these paths rather than root-level copies. The one exception is LicensePlist:
its build-tool plugin reads only `license_plist.yml` from the project root, so
that file lives at the root, and its `packagePaths` list the local packages'
`Package.swift` files.

## Quality & releases

- **CI:** relevant PRs/main changes get portable policy checks. Native changes
  also request an unsigned build and separate simulator unit/UI test jobs when
  the macOS visibility gate permits them. A green portable check is not evidence
  of an iOS build. Component workflows validate their own paths separately.
- **Stable:** reviewed version bump, matching `v<MARKETING_VERSION>` tag or
  manual Release run, validation/build/tests, protected publishing and a
  stable-source update PR.
- **Nightly:** daily **03:00 UTC**, immutable dated pre-release, build/tests and
  checksums; never promoted into the stable source listing.
- **Maintenance automation:** grouped dependency updates, periodic validation of
  narrow green updates, localisation upkeep and failure triage. Reviewed version
  bumps can trigger stable releases automatically; risky changes stay manual.

## Trust & contribution

Local signing keeps signing work on-device; optional remote flows have different
trust boundaries. Archives are validated before extraction, and the local
install server uses a device-specific TLS identity. Do not put credentials in
issues. The rules every change follows — dependency direction, the locked source
roots, Swift 6 strict concurrency, the security invariants above, linear
rebase-only history and the verification gates — are in
[`CONTRIBUTING.md`](CONTRIBUTING.md), [`CONVENTIONS.md`](CONVENTIONS.md) and
[`Docs/Architecture.md`](Docs/Architecture.md). Security reports belong in
[`SECURITY.md`](SECURITY.md). Releases and their notes are curated through
[`.github/release.yml`](.github/release.yml); the current summary lives in
[`CHANGELOG.md`](CHANGELOG.md).

VexSign is licensed under GPL-3.0 — see [`LICENSE`](LICENSE).
