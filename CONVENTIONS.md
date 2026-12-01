# VexSign Engineering Conventions

## Git & Commit Discipline
- **Author**: `iyanmahbub <iyanmahbub@users.noreply.github.com>`
- **Subject**: `<type>(<scope>): <imperative summary>` (50–72 chars, lowercase type/scope, no trailing period)
- **Body**: Blank second line followed by 3–5 concise technical bullet points (`- ...`) covering architectural rationale, concurrency/memory guarantees, and edge cases.
- **Hooks**: `.githooks/` is active via `git config core.hooksPath .githooks`. Pre-commit auto-syncs aliases, strips trailing whitespace, runs `swiftformat` if available, and enforces `make verify` and `git diff --check`.

## Swift 6 & Architecture Boundaries
- `VexSign/Features/` communicates with `Storage/`, `Security/`, and `Networking/` exclusively via `Sendable` protocol ports in `VexSign/Shared/Protocols/`, injected by `@MainActor @Observable AppContainer`.
- Keep all 10 synchronized source roots under `VexSign/` intact.
- Never delete `Packages/` C++/Rust signing engines (`Zsign`, `OpenSSL`, `idevicekit`).
- Never modify `.github/workflows/` without explicit release-engineering review.
