# VexSign Engineering Contract

These rules apply to every subsequent task throughout this repository. The target architecture is a clean-room, production-grade Swift 6 / C++20 / Rust codebase. This contract defines requirements; it does not certify that existing code already satisfies them.

## Autonomous Write, Verify, Test, and Fix Loop

Never commit or push broken or failing code. After making changes and before every commit or push, run the entire applicable verification sequence:

```sh
set -e
make verify
if command -v swiftformat >/dev/null 2>&1; then swiftformat --lint .; fi
if command -v swiftlint >/dev/null 2>&1; then swiftlint --strict; fi
```

`make verify` includes `Tools/Validation/repository-validation/check_project_wiring.py` and its regression tests. This is the canonical wiring checker location; do not substitute a nonexistent path or omit the wiring gate.

When Xcode and a compatible simulator are available, also run `make test`. Confirm simulator availability with `xcrun simctl list devices available` before selecting the applicable test environment.

If any applicable check or test fails, diagnose and fix the root cause, then rerun the entire sequence until every applicable check passes. Resolve code warnings rather than suppressing them. Only then commit and push. Never weaken tests, bypass failing gates, or hide diagnostics to obtain a passing result. Explicitly report unavailable tools and environment-dependent skips; a skipped check is not a successful check. Missing tools must not be represented as full build or simulator coverage.

## Read Before Rewrite

Before replacing any existing file, read it and inspect its edge cases, iOS version checks, platform workarounds, Xcode target memberships, and regression tests. Preserve every critical fix as behavior and regression coverage during the rewrite. Do not replace an implementation until its compatibility, safety, and project-wiring requirements are understood.

## First-Party Identity and Headers

Eliminate legacy references, comments, credits, and identifiers from Feather, ESign, AltStore, and upstream forks in first-party Swift and C++ code as it is rewritten. Independently implement replacements rather than merely relabeling copied code. Preserve legally required license notices and third-party attribution; branding cleanup must not misrepresent provenance.

Every first-party Swift file must begin with exactly these two header lines, substituting its actual filename:

```swift
//  <FileName>.swift
//  VexSign
```

Do not add author banners, bot tags, or generated-code disclaimers to first-party code comments. Do not include `Co-authored-by` trailers, bot tags, or generated-code disclaimers in commit messages or pull request descriptions. Keep commit messages, files, and comments focused on concrete engineering changes, without workflow-stage labels or generation-origin terminology.

## Code Style

Do not write obvious comments such as `// Initialize manager`. Only document non-obvious algorithms, Mach-O byte offsets, memory-safety invariants, or Apple Security edge cases. Prefer clear names, small interfaces, and explicit failure handling over explanatory clutter.

## Swift 6 Strict Concurrency

Use Swift 6 strict concurrency. All models must be immutable `Sendable` value types. UI state must use `@Observable` and `@MainActor`. All I/O, networking, ZIP streaming, and signing pipelines must run inside isolated actors. Do not block the main actor with filesystem, archive, or cryptographic work. Preserve cancellation and isolation across protocol boundaries.

Use C++20 for native C++ implementations and Rust for Rust components. Keep native ownership, buffer bounds, and lifetime requirements explicit at language boundaries.

## Folder Synchronization and Alias Contract

Maintain exactly these ten synchronized source roots as direct children of `VexSign/`, preserving their existing subdirectories:

- `App`
- `Features`
- `DesignSystem`
- `Shared`
- `Services`
- `Storage`
- `Networking`
- `Security`
- `System`
- `Resources`

Never nest one synchronized source root inside another or introduce an additional synchronized root. Ordinary organizational subdirectories inside a root are allowed. Treat source moves as build changes and preserve Xcode folder synchronization and target membership.

Never edit root `app-repo.json` directly. Edit `VexSign/Resources/Templates/app-repo.json`, then run:

```sh
python3 Tools/Validation/repository-validation/sync_repo_aliases.py --write
```

## Clean Architecture and Ports

Within the first-party architecture, `Features/` may depend only on `Shared/` and `DesignSystem/`. Features communicate with `Services/`, `Storage/`, and `Security/` exclusively through injected protocol ports defined in `Shared/Protocols/`; never import concrete implementations or reach them through singletons. Keep dependency composition in `App/`, outside feature code. Platform framework imports do not grant permission to bypass these boundaries.

## Security, Performance, and Privacy

- Use APFS `clonefile` for zero-copy IPA duplication on supported volumes. Handle unsupported filesystems and cross-volume failures explicitly with a safe, bounded copy fallback; never assume cloning succeeded.
- Enforce Zip-Slip path boundaries on every archive extraction, including absolute paths, traversal components, and symlink escapes. Validate destinations before writing outside trusted staging boundaries.
- Store credentials using hardware-bound Keychain protection and Secure Enclave-backed keys where supported. Secure Enclave cannot hold arbitrary certificate private-key formats; preserve those through appropriately protected Keychain storage rather than pretending they are enclave-resident. Never persist secrets in plaintext or silently downgrade required protection.
- Sanitize sensitive log values with the exact replacement `***REDACTED***`. Do not emit secrets or device identifiers through errors, diagnostics, or telemetry.
- Use only mock or synthetic test fixtures. Never add real UDIDs, certificates, private keys, provisioning credentials, or user data to tests.

## Git Identity and Commit Style

Configure repository-local commit identity as `raynmahbub <raynmahbub@users.noreply.github.com>`. Use concise Conventional Commits such as `feat(core): ...`, `refactor(security): ...`, and `chore(arch): ...`. Use `[skip ci]` for minor intermediate commits; run full CI at architecture milestones without that marker.
