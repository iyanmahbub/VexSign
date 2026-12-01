# Changelog

Notable changes to VexSign are recorded here. Release notes follow the update
note categories used on ColorOS builds so every release reads the same way in
the app, on GitHub and on the product site. The version in the Xcode project is
the single source of truth for marketing versions.

## v1.0.0

### ⚡ Smoothness & Performance

- APFS zero-copy workspaces: IPA staging uses `clonefile(2)` with a streaming
  fallback, so large imports no longer copy bytes twice.
- Icon previews decode once per settings appearance instead of on every
  SwiftUI reconstruction of the App Icon screen.
- Repository and catalog feeds share one fetch policy (size caps, ETag
  caching, last-known-good snapshots) across foreground and background sync.

### 🎨 Design & Interactions

- iOS 26/27 adaptive icon set: Light (frosted crystal-silver glass with a
  sapphire shield), Dark (obsidian with a cyan-blue rim-lit shield), Clear and
  Tinted (alpha-channeled luminance glyph layers).
- Alternate icons — Dark, Clear and Violet — registered in `Info.plist` and
  selectable in Settings → App Icon beside the classic set.
- Control Center and Lock Screen controls (iOS 18+): Refresh Expiring Apps and
  Open VexSign Signer, plus the refreshed Liquid Glass brand surfaces
  (`VexSign/Resources/brand/`).
- Product site rebuilt in the same dark glass language with a hardware preview,
  setup tabs and live release download sync.

### 🔐 Security & Privacy

- Hardware Keychain vault stays `ThisDeviceOnly`; certificates, credentials and
  identity material never touch `UserDefaults`, plists or logs.
- Preflight binary audits run before any install path: archive validation,
  Zip-Slip defence and designated-requirement checks are fail-closed.
- `DiagnosticRedactor` covers every diagnostic export; local activity analytics
  remain opt-in and off by default.

### 🔗 Connectivity & Transfers

- Loopback HTTPS OTA install and tunnel transport through the self-hosted Web
  Manager, with a device-issued TLS identity that companions must trust
  explicitly.
- Encrypted `.vexbackup` archives: passphrase-confirmed opens with an
  authenticated preview before any change is applied.
- Companion apps (Apple TV, Vision Pro, Watch) and widgets exchange state only
  through the bounded shared app-group payload.

### 🛠 System Stability

- `make verify` is the enforced gate loop (90 portable checks) and the
  pre-push hook; `git diff --check` runs beside it, and commit titles are
  checked on the way in.
- Swift 6 strict-concurrency, singleton, detached-task and `try?` ratchets
  keep regressions from landing silently.
- Linear, rebase-only history with a single reviewed root file set
  (`CONTRIBUTING.md`, `CONVENTIONS.md`, `SECURITY.md` included).
