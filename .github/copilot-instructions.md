# Repository instructions

VexSign is a native SwiftUI iOS workspace for on-device IPA signing, app
management and repository tooling, with companion apps and self-hosted services.
Work in this repository follows these rules.

## Loop

Inspect first. Then write. Then run `make verify` and `git diff --check`, fix
until both are green, and only then commit and push. The `Makefile` is the
supported entry point; `make help` lists every target.

## Architecture

- Ten synchronized source roots under `VexSign/` (`App`, `Features`, `Shared`,
  `Storage`, `Networking`, `System`, `Security`, `DesignSystem`, `Services`,
  `Resources`). Never nest one root inside another.
- One-way dependencies: `Features/` uses only `Shared/` contracts and
  `DesignSystem/`; adapters implement those ports; composition happens once in
  `App/Composition`. Read `Docs/Architecture.md` before moving code.
- Swift 6 strict concurrency. Do not grow the ratchet baselines: no new
  singletons, no new unstructured detached work, no new `try?` where a thrown
  error carries meaning.

## Files

- First-party Swift headers are `//  <FileName>` / `//  VexSign`, nothing else.
- New indented lines use four spaces; multi-line literals carry no trailing
  comma. Keep changed lines swiftformat-clean.
- User-facing strings are localized through the catalog
  (`sync-strings.py --write`).

## Security invariants

Preserve, without exception: APFS `clonefile(2)` staging, Zip-Slip defence,
Keychain `ThisDeviceOnly`, and `DiagnosticRedactor` on diagnostic exports. No
background installation and no JIT claims exist or may be added.

## Content

- Do not reintroduce upstream derivative branding or legacy identifiers removed
  by the clean-room scrub (first-party code, catalogs, docs, tests). License
  notices under `Packages/Vendor/` and `license_plist.yml` are mandatory and
  stay untouched.
- Keep vocabulary clean: the banned words are the ones the `commit-msg` hook
  rejects (its pattern is the canonical list). Do not use them in authored
  files, comments or commit messages.
- `README.md` carries the capability disclosure table; any new declared
  `Info.plist` key or entitlement must be added there in the same change.

## Tests

Ship a regression test with every app-source change (VexSignTests/ or the
affected package's suite). RepositorySourceFixture body-ordering assertions pin
several signing-workflow files; read a file fully before rewriting it.
