# Contributing to VexSign

Binding rules for every change in this repository. They are not advisory: a
change that violates them is incomplete regardless of whether it compiles. The
longer architectural rationale lives in [`Docs/Architecture.md`](Docs/Architecture.md).

## Get started

```bash
git clone https://github.com/raynmahbub/VexSign.git
cd VexSign
make bootstrap   # validate environment, resolve packages
make verify      # portable checks; no Xcode required
make hooks       # install the commit-msg, pre-commit and pre-push hooks
```

`Makefile` is the supported entry point; `make help` lists every target. Use
`VexSign.xcworkspace` in Xcode and the `VexSign` scheme for the app.

## Write, verify, fix

Work proceeds in one direction only: change, then verify, then fix, then merge.
Nothing is committed while a gate is red.

1. Write the change.
2. `make verify` — the portable gate, including
   `Tools/Validation/repository-validation/check_project_wiring.py`, the
   architecture-boundary suites and the security-policy suites. It also runs
   `git diff --check`-clean expectations for whitespace; run
   `git diff --check` before every push. The installed hooks enforce the loop:
   `.githooks/pre-commit` runs the fast gates, `.githooks/commit-msg` checks the
   commit title, and `.githooks/pre-push` runs `make verify` together with
   `git diff --check` (`make hooks` installs them all).
3. `swiftformat --lint .` when installed; `swiftlint --strict` when installed.
   An absent tool is skipped, never bypassed by editing its configuration.
4. `make test` when Xcode and a simulator are available. On a host without
   Xcode, say so explicitly in the handoff rather than implying coverage.
5. Diagnose every failure to its root cause and repeat from the top. Benching a
   gate, widening a baseline file, or a new lint suppression comment is not a
   fix; it is a finding to explain.

Baselines under `Tools/Validation/` are ratchets: they may shrink, never grow.
Adding an entry to one is allowed only with a comment explaining the constraint
that forces it.

## Repository invariants

These are permanent. A structural change that needs one revised updates
`Docs/Architecture.md` in the same commit.

### Source roots (locked)

The ten synchronized roots under `VexSign/` are fixed:

`App`, `Features`, `DesignSystem`, `Shared`, `Services`, `Storage`,
`Networking`, `Security`, `System`, `Resources`.

Their existing subdirectories stay where they are; never nest one synchronized
root inside another, and never add a root outside this set. Companion targets
synchronize their own folders under `Platform/`. A folder-synchronized move is a
build change: `check_project_wiring.py` gates it before Xcode runs.

### Dependency direction (unidirectional)

- `Features/` depends on `Shared/` and `DesignSystem/` only.
- Every other collaborator — `Services/`, `Storage/`, `Security/`,
  `Networking/` — reaches a feature as an injected protocol port declared in
  `Shared/Protocols/`. A feature importing a concrete service, storage type or
  database handle is an architecture violation, not a shortcut.
- Composition happens once, in `App/Composition`. No feature constructs its own
  dependency graph, and no singleton is introduced to avoid threading a port.
- A port describes intent in domain terms; it does not leak `URLSession`,
  `FileHandle`, `SQLite` or `SecItem` types into a feature.

### Swift 6 strict concurrency

- Models are immutable `Sendable` value types. No reference types cross an
  isolation boundary unless they are `actor` instances or explicitly
  `@unchecked Sendable` with a documented invariant.
- UI state is `@Observable` and `@MainActor`. Views never own I/O.
- File, network, archive, ZIP-streaming and signing work runs inside dedicated
  `actor` types. Unstructured `Task` use needs a lifetime: store the handle and
  cancel it, or justify why the work must outlive its owner.
- Long transfers are cancellable at suspension points and must leave no partial
  artifact behind on cancellation.

### Security invariants

- **APFS clonefile:** duplicate an IPA with `clonefile(2)` on APFS for zero-copy
  staging; fall back to a streaming copy only when the destination volume
  differs.
- **Zip-Slip defence:** every archive extraction validates the resolved
  destination against the extraction root before writing — no absolute paths, no
  `..` traversal, no symlink escapes, no unbounded expansion.
- **Keychain `ThisDeviceOnly`:** credentials live in the Keychain behind an
  access control that requires a hardware-bound key (Secure Enclave where
  present) with device-only accessibility; never in `UserDefaults`, plists, logs
  or a bundled database.
- **`DiagnosticRedactor`:** logs and diagnostic exports redact secrets, tokens,
  profile contents and identifiers (`***REDACTED***`); a raw print of user data
  is a defect.
- Prefer streaming over whole-file buffers for signable payloads, and bound
  every in-memory collection that grows with archive or catalogue size.

## Git history and integration

- History is linear and rebase-only: rebase onto the target and fast-forward.
  Merge commits, revert-of-merge noise and force-pushes of shared history are
  not used.
- Land each change as a single verified commit on the assigned branch; never
  leave a red gate behind.
- Committed fixtures are synthetic. Real UDIDs, certificates, provisioning
  profiles, Apple IDs, device serial numbers and Anisette machine identifiers
  never enter the repository or a test bundle.
- No upstream fingerprints: first-party work stands alone. Do not add
  attribution banners or references to other signer applications — not in code,
  comments, file names or notes. Mandatory third-party licence notices belong
  only in `Packages/` and `license_plist.yml`.

## Commit contract

- Subject: `<type>(<scope>): <imperative summary>`, at most 72 characters,
  lowercase type (`feat`, `fix`, `refactor`, `perf`, `build`, `test`, `docs`,
  `chore`), no trailing period, no issue number in the subject.
- Body: one blank line after the subject, then a short technical description of
  what changed and why. Bullets, not prose. Cover the reasoning a reviewer
  cannot recover from the diff:
  - the architectural rationale and the alternative that was rejected;
  - the concurrency guarantee — which actor or `@MainActor` context owns the
    state, and what happens on cancellation or re-entrancy;
  - the edge cases handled — empty input, malformed archive, expired
    certificate, interrupted extraction, disk-full, stale cache.
- Author and Committer are both exactly
  `raynmahbub <raynmahbub@users.noreply.github.com>`. Verify with
  `git log -1 --format='%an <%ae>%n%cn <%ce>'` before pushing.
- No `Co-authored-by`, `Signed-off-by`, bot accounts, generated-by notices or
  tool attributions in commit messages or source comments.

## Source files

- Every first-party `.swift`, `.h`, `.m` and `.mm` file under `VexSign/`,
  `Platform/` and `VexSignTests/` starts with exactly:

  ```swift
  //  <FileName>
  //  VexSign
  ```

  Nothing precedes it, and no attribution or generator banner follows it.
- Comments explain what the code cannot: Mach-O and CMS byte offsets, ZIP
  central-directory invariants, `SecKey` lifetime rules, a workaround for a
  platform defect with a reference, an intentionally relaxed guarantee. Delete
  comments that restate the next line or narrate an edit. Public API gets doc
  comments that state preconditions and failure modes.

## Read before rewrite

Before replacing an existing file, read it end to end and account for:

- conditional compilation (`#if os(...)`, `#available`, deployment floors) and
  why each branch exists;
- the Xcode target membership of every path touched — the project is
  folder-synchronized, and a file moved between synchronized roots changes what
  compiles;
- call sites, protocol conformances and test fixtures that name the symbol;
- the reason a non-obvious guard is there. If the reason is unknown, find it
  before deleting it.

A rewrite that silently drops an availability floor or a target membership is a
regression even when the new code is better.

## Related documents

- [`CONVENTIONS.md`](CONVENTIONS.md) — the distilled day-to-day rules.
- [`Docs/Architecture.md`](Docs/Architecture.md) — dependency rules, invariants
  and the verification gates in detail.
- [`SECURITY.md`](SECURITY.md) — vulnerability reporting and disclosure.
- [`CHANGELOG.md`](CHANGELOG.md) — release notes, in the shared update-note
  categories configured in [`.github/release.yml`](.github/release.yml).
- [`.github/copilot-instructions.md`](.github/copilot-instructions.md) — the
  short form automation reads when working in this tree.
