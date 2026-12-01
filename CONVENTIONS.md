# VexSign Engineering Conventions

## Git, Rebase-Only Merge & Commit Discipline
- **Author & Committer**: `iyanmahbub <iyanmahbub@users.noreply.github.com>` (`GIT_COMMITTER_DATE` aligned with `GIT_AUTHOR_DATE` whenever rebasing or amending).
- **Linear History & Rebase-Only Policy**: Maintain a strictly linear, single-parent commit graph (`git rev-list --merges --count HEAD` must stay `0`). Integrate changes via rebase-only fast-forward workflows — never introduce merge commits, `Co-authored-by` / `Signed-off-by` trailers, or automated attributions.
- **Subject**: `<type>(<scope>): <imperative summary>` (50–72 chars, lowercase type/scope, no trailing period).
- **Body**: Blank second line followed by 3–5 concise technical bullet points (`- ...`) covering architectural rationale, concurrency/memory guarantees, and edge cases.
- **Hooks**: `.githooks/` is active via `git config core.hooksPath .githooks`. Pre-commit auto-syncs aliases, strips trailing whitespace, runs `swiftformat` when installed, and enforces `make verify` and `git diff --check`.

## Mandatory Self-Healing Verification Loop
Every change follows a closed verification loop before any commit or push:
1. **Inspect** neighboring modules, protocol ports, and validation scripts first.
2. **Write** minimal, scoped Swift 6 / C++20 / Rust / Python changes with matching regression tests.
3. **Verify** by running `python3 .github/scripts/quick_check.py --root .`, `make verify`, `git diff --check`, and every affected suite under `Tools/Validation/`.
4. **Diagnose & Fix** any syntax, localization, asset catalog, wiring, or policy failure immediately and re-run the full verification suite until 100% of gates pass with zero errors.

## Swift 6 & Architecture Boundaries
- `VexSign/Features/` communicates with `Storage/`, `Security/`, `Networking/`, and `System/` exclusively via `Sendable` protocol ports in `VexSign/Shared/Protocols/`, injected by `@MainActor @Observable AppContainer`.
- Keep all 10 synchronized source roots under `VexSign/` intact.
- Never delete `Packages/` C++/Rust signing engines (`Zsign`, `OpenSSL`, `idevicekit`).
- Never modify `.github/workflows/` without explicit release-engineering review.
