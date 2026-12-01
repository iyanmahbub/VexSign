# Copilot & Engineering Instructions

- Follow `CONVENTIONS.md` for all code, commit, and architectural decisions.
- Use Swift 6 strict concurrency (`Sendable` ports, `@MainActor @Observable AppContainer`).
- Run `make verify` and `git diff --check` before every commit.
- Keep all first-party `.swift`, `.h`, `.m`, and `.mm` file headers normalized to:
  ```swift
  //  <FileName>
  //  VexSign
  ```
