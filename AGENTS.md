# VexSign Engineering Contract

These rules apply to every subsequent task throughout this repository. The target architecture is a clean-room, production-grade Swift 6 / C++20 / Rust codebase. This contract defines requirements; it does not certify that existing code already satisfies them.

## Read Before Rewrite

Before replacing any existing file, read it and inspect its edge cases, iOS version checks, platform workarounds, and regression tests. Preserve every critical fix as behavior and regression coverage during the rewrite. Do not replace an implementation until its compatibility and safety requirements are understood.

## First-Party Identity and Headers

Eliminate legacy references, comments, and identifiers from Feather, ESign, AltStore, and upstream forks in first-party code as it is rewritten. Independently implement replacements rather than merely relabeling copied code. Preserve legally required license notices and third-party attribution; branding cleanup must not misrepresent provenance.

Every first-party Swift file must begin with exactly these two header lines, substituting its actual filename:

```swift
//  <FileName>.swift
//  VexSign
```

Do not add author banners, bot tags, or generated-code disclaimers to first-party code comments. Do not include `Co-authored-by` trailers, bot tags, or AI-generated disclaimers in commit messages or pull request descriptions.

## Code Style

Do not write obvious comments such as `// Initialize manager`. Only document non-obvious algorithms, Mach-O byte offsets, memory-safety invariants, or Apple Security edge cases. Prefer clear names, small interfaces, and explicit failure handling over explanatory clutter.

## Swift 6 Strict Concurrency

Use Swift 6 strict concurrency, immutable `Sendable` value models, and `@Observable` plus `@MainActor` for UI state. Isolate all I/O, networking, ZIP streaming, and signing pipelines in actors. Do not block the main actor with filesystem, archive, or cryptographic work. Preserve cancellation and isolation across protocol boundaries.

Use C++20 for native C++ implementations and Rust for Rust components. Keep native ownership, buffer bounds, and lifetime requirements explicit at language boundaries.

## Folder Synchronization and Alias Contract

Maintain exactly these ten synchronized source roots as direct children of `VexSign/`:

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

Within the first-party architecture, `Features` may depend only on `Shared` and `DesignSystem`. Features communicate with `Services`, `Storage`, and `Security` exclusively through injected protocol ports defined in `Shared`; never import concrete implementations or reach them through singletons. Keep dependency composition in `App`, outside feature code. Platform framework imports do not grant permission to bypass these boundaries.

## Security, Performance, and Privacy

- Use APFS `clonefile` for zero-copy IPA duplication on supported volumes. Handle unsupported filesystems and cross-volume failures explicitly with a safe, bounded copy fallback; never assume cloning succeeded.
- Enforce Zip-Slip boundaries on every archive extraction, including absolute paths, traversal components, and symlink escapes. Validate destinations before writing outside trusted staging boundaries.
- Store credentials using hardware-bound Keychain protection and Secure Enclave-backed keys where supported. Secure Enclave cannot hold arbitrary certificate private-key formats; preserve those through appropriately protected Keychain storage rather than pretending they are enclave-resident. Never persist secrets in plaintext or silently downgrade required protection.
- Sanitize sensitive log values with the exact replacement `***REDACTED***`. Do not emit secrets or device identifiers through errors, diagnostics, or telemetry.
- Use only mock or synthetic test fixtures. Never add real UDIDs, certificates, private keys, provisioning credentials, or user data to tests.

## Git and Verification

Configure repository-local commit identity as `raynmahbub <raynmahbub@users.noreply.github.com>`. Use concise Conventional Commits such as `feat(core): ...`, `refactor(security): ...`, and `chore(build): ...`. Use `[skip ci]` for minor intermediate commits; run full CI at phase milestones without that marker.

Before every `git push`, run:

```sh
make verify
if command -v swiftformat >/dev/null 2>&1; then swiftformat .; fi
if command -v swiftlint >/dev/null 2>&1; then swiftlint --strict; fi
```

Fix all verification, formatting, and lint warnings and errors before pushing. If formatting changes files, inspect those changes, rerun verification, and include the intended changes in the commit before pushing. Report unavailable optional tools explicitly; never present skipped checks as successful runs. Do not bypass failing gates or weaken tests to obtain a passing result.
