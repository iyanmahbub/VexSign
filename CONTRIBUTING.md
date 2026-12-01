# Contributing to VexSign

1. Follow `CONVENTIONS.md` for commit formatting (`<type>(<scope>): <summary>` with bulleted technical body) and Swift 6 strict concurrency boundaries.
2. Run `make verify` and `git diff --check` before committing.
3. Keep `VexSign/Features/` decoupled from `Storage/`, `Security/`, and `Networking/` via `Sendable` protocol ports in `VexSign/Shared/Protocols/`.
4. Never commit certificates, private keys, or provisioning profiles.
