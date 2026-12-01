# Engineering & Contributor Instructions

## Clean Architecture & Swift 6 Rules
- Follow `CONVENTIONS.md` and `CONTRIBUTING.md` for all architectural and commit decisions.
- `VexSign/Features/` communicates with `Storage/`, `Security/`, `Networking/`, and `System/` exclusively via `Sendable` protocol ports in `VexSign/Shared/Protocols/`, injected by `@MainActor @Observable AppContainer`.
- Inspect neighboring files before writing code; mimic existing Swift 6 naming conventions (`Sendable`, `@MainActor @Observable`, `actor`), folder structures, and error-handling patterns. Avoid generic names like `handleData` or `tempResult`.
- Do not leave obvious explanatory comments; only comment *why* complex logic exists, and keep file headers strictly to:
  ```swift
  //  <FileName>
  //  VexSign
  ```

## Mandatory Self-Healing Verification Loop
- Run the full local verification loop on every task until 100% green with zero errors:
  1. Inspect target files, contracts, and `Tools/Validation/` gates.
  2. Write scoped implementation and regression tests.
  3. Execute `python3 .github/scripts/quick_check.py --root .`, `make verify`, `git diff --check`, and all relevant scripts under `Tools/Validation/`.
  4. If any check, resource audit, localization sync, or policy gate fails, diagnose and repair the root cause immediately, then re-run until every gate passes 100% green.

## Git, Linear History & Rebase-Only Merge Policy
- Commit strictly as `iyanmahbub <iyanmahbub@users.noreply.github.com>`, matching `GIT_COMMITTER_DATE` to `GIT_AUTHOR_DATE` whenever rebasing or amending.
- Preserve a 100% linear commit history using rebase-only merges (zero merge commits).
- Run `git log -n 5 --oneline` first and match the Conventional Commit prefix (`<type>(<scope>): <summary>`) plus a blank second line and bulleted technical body (`- ...`).
- Never include `Co-authored-by` or `Signed-off-by` trailers, automated signatures, or external fork attributions in code, docs, or commit messages.
- Group related changes into logical atomic commits, keep diffs tightly scoped, and never hardcode secrets or API keys.
