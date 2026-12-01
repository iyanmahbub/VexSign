# Engineering & Contributor Instructions

## Clean Architecture & Swift 6 Rules
- Follow `CONVENTIONS.md` and `CONTRIBUTING.md` for all architectural and commit decisions.
- `VexSign/Features/` communicates with `Storage/`, `Security/`, and `Networking/` exclusively via `Sendable` protocol ports in `VexSign/Shared/Protocols/`, injected by `@MainActor @Observable AppContainer`.
- Inspect neighboring files before writing code; mimic existing Swift 6 naming conventions (`Sendable`, `@MainActor @Observable`, `actor`), folder structures, and error-handling patterns. Avoid generic names like `handleData` or `tempResult`.
- Do not leave obvious explanatory comments; only comment *why* complex logic exists, and keep file headers strictly to:
  ```swift
  //  <FileName>
  //  VexSign
  ```

## Git & Commit Discipline
- Before committing, dynamically copy author name and email from `git log -1 --format="%an <%ae>"` and set them locally via `git config user.name` and `git config user.email`.
- Run `git log -n 5 --oneline` first and strictly match the casing, Conventional Commit prefix, and senior-engineer tone of previous commits.
- Never include `Co-authored-by` trailers, bot signatures, or AI/Agent/Phase/Step attributions in commits or PRs.
- Group related changes into 1–2 atomic, logical commits instead of committing per file, and align `GIT_COMMITTER_DATE` with `GIT_AUTHOR_DATE` whenever rebasing or amending.
- Keep diffs minimal and strictly scoped to the task; never hardcode secrets or API keys.
- Run `make verify` and `git diff --check` until 100% green before committing and pushing.
- Write brief, direct PR titles and plain-text descriptions from a solo developer's perspective—no emojis, markdown tables, or verbose summaries.
