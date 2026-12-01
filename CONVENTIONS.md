# Conventions

The working rules for this repository, distilled from `CONTRIBUTING.md` and
`Docs/Architecture.md`. Gates enforce most of them (`make verify`); the rest are
review contract.

## Commits

- Conventional Commit titles: `type(scope): summary` in the imperative. Types in
  use: `feat`, `fix`, `docs`, `refactor`, `test`, `chore`, `build`, `ci`,
  `perf`, `style`.
- The body explains what changed and why, as technical bullets. Author and
  committer are the same person; history is linear and rebase-only.
- The `commit-msg` hook checks the title shape and rejects words that must not
  appear in commit messages.

## Source layout

- Ten synchronized roots under `VexSign/` compile into the app target; nothing
  sits inside another root. Companions compile `Platform/` folders plus the few
  files they share with the app (`check_project_wiring.py`).
- Dependency direction is one-way: `Features/` depends on `Shared/` protocols
  and `DesignSystem/`; adapters in `Services/`, `Storage/`, `Networking/`,
  `Security/`, `System/` implement those ports and are composed once in
  `App/Composition`. A feature never imports an adapter.
- Swift 6 strict concurrency is the target mode; new diagnostics must not grow
  the ratchet baselines (`singleton-freeze.py`, `detached-task-audit`,
  `strict-concurrency-ratchet`, `error-discipline.py`).

## Files

- First-party `.swift/.h/.m/.mm` headers are two lines: `//  <FileName>` then
  `//  VexSign`. No generated Xcode template headers, no author lines.
- New indented lines use four spaces (`.swiftformat` `indent 4`). The tab
  backlog is a ratchet: it may shrink, never grow.
- Multi-line argument and collection literals carry no trailing comma.
- User-facing strings go through the localization catalog; run
  `python3 Tools/Validation/repository-validation/sync-strings.py --write`
  after adding one.

## Data and resources

- `VexSign/Resources/Templates/app-repo.json` is the canonical feed; the root
  `app-repo.json` is a mirror regenerated with
  `python3 Tools/Validation/repository-validation/sync_repo_aliases.py --write`.
- `Config/BuildSettings/iOS/Info.plist` is the only place bundle keys are
  declared; declared capabilities must be disclosed in the README table.
- Alternate icon art lands at `VexSign/Resources/` (bundle root) as
  `<name>@2x.png`/`<name>@3x.png`; the adaptive trio lives in
  `VexSign/Resources/Assets.xcassets/AppIcon.appiconset` and must stay opaque
  RGB 1024² (`check_ios_icon_assets.py`).

## Security invariants

Never break these, in any language: APFS `clonefile(2)` staging with streaming
fallback, Zip-Slip defence on every extraction, Keychain `ThisDeviceOnly` for
all credential material, and `DiagnosticRedactor` on every diagnostic export.

## Clean room

Do not reintroduce upstream derivative branding or legacy identifiers from the
clean-room scrub in first-party code, catalogs, docs or tests. Mandatory
third-party license notices under `Packages/Vendor/` and `license_plist.yml`
stay exactly as they are.

## Verification loop

Write → `make verify` + `git diff --check` → fix until green → commit → push.
The hooks enforce the same loop: `pre-commit` runs the fast gates, `commit-msg`
checks the title, `pre-push` runs the full suite.
