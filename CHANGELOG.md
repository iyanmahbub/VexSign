# Changelog

## VexSign v1.0.0

### ⚡ Smoothness & Performance
- Zero-copy APFS staging and streaming IPA extraction for rapid on-device signing.
- Coalesced repository sync with ETag / Last-Modified conditional requests and offline snapshot caching.
- Bounded background task assertions with deterministic expiration reconciliation.

### 🎨 Design & Interactions
- Native SwiftUI workspace across Library, App Store, Home, Activity, and Settings.
- Adaptive iOS 26/27 Liquid Glass app icons (Light, Dark, Tinted, Clear) and alternate icon sets.
- Control Center & Lock Screen `ControlWidget` triggers for refreshing expiring apps and opening the signer.

### 🔐 Security & Privacy
- On-device Zsign signing with preflight entitlement, provisioning profile, and extension compatibility checks.
- Archive extraction validates every entry against symlink escapes and path traversal before writing.
- Device-local TLS identity for Web Manager and OTA installation with constant-time credential verification.

### 🔗 Connectivity & Transfers
- Local HTTPS `itms-services://` installation, paired-device/IDevice bridge, and LiveContainer guest handoff.
- Background download manager with pause/resume controls, speed tracking, and Live Activities.
- AltStore/SideStore-compatible repository feed (`app-repo.json`) and 1-tap source deep links (`vexsign://`, `altstore://`, `sidestore://`).

### 🛠 System Stability
- Strict Swift 6 concurrency boundaries with `Sendable` protocol ports injected by `@MainActor @Observable AppContainer`.
- 90+ automated repository, security, architecture, and contract validation gates via `make verify`.
