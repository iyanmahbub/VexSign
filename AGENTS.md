# Repository Operating Rules

Binding rules for every change in this repository. They are not advisory: a
change that violates them is incomplete regardless of whether it compiles.

## Commit contract

- Subject: `<type>(<scope>): <imperative summary>`, at most 72 characters,
  lowercase type (`feat`, `fix`, `refactor`, `perf`, `build`, `test`, `docs`,
  `chore`), no trailing period, no issue number in the subject.
- Body: one blank line after the subject, then a short technical description of
  what changed and why. Bullets, not prose. Cover the reasoning that a reviewer
  cannot recover from the diff:
  - the architectural rationale and the alternative that was rejected;
  - the concurrency guarantee — which actor or `@MainActor` context owns the
    state, and what happens on cancellation or re-entrancy;
  - the edge cases handled — empty input, malformed archive, expired
    certificate, interrupted extraction, disk-full, stale cache.
- Author and Committer are both exactly
  `raynmahbub <raynmahbub@users.noreply.github.com>`. Verify with
  `git log -1 --format='%an <%ae>%n%cn <%ce>'` before pushing.
- No `Co-authored-by`, `Signed-off-by`, bot accounts, generated-by notices, or
  tool attributions in commit messages, pull-request text, or source comments.

## Write, verify, test, fix

Work proceeds in one direction only: change, then verify, then fix, then merge.
Nothing is committed while a gate is red.

1. Write the change.
2. `make verify` — the portable gate, including
   `Tools/Validation/repository-validation/check_project_wiring.py`, the
   architecture-boundary suites and the security-policy suites.
3. `swiftformat --lint .` when installed; `swiftlint --strict` when installed.
   An absent tool is skipped, never bypassed by editing its configuration.
4. `make test` when Xcode and a simulator are available. On a host without
   Xcode, say so explicitly in the handoff rather than implying coverage.
5. Diagnose every failure to its root cause and repeat from the top. Benching a
   gate, widening a baseline file, or an `// swiftlint:disable` on a new line is
   not a fix; it is a finding to explain.

## Integration gate

Do not open a pull request. Integrate directly with a local fast-forward
when the execution environment permits changing branches and pushing `main`.
If it does not, leave the verified commit on the assigned branch and report
that integration is blocked.

Once every available gate is green on a working branch:

```
git fetch origin
git rebase origin/main
git checkout main
git merge --ff-only <branch>
git branch -d <branch>
git push origin main
```

The rebase must be clean and the merge must be fast-forward. If either
refuses, the branch is not ready — resolve it on the branch, re-run every gate,
and only then retry. Never force-push `main`, never rewrite published history.

## Read before rewrite

Before replacing an existing file, read it end to end and account for:

- conditional compilation (`#if os(...)`, `#available`, deployment floors) and
  why each branch exists;
- the Xcode target membership of every path touched — the project is
  folder-synchronized, and a file moved between synchronized roots changes what
  compiles;
- call sites, protocol conformances, and test fixtures that name the symbol;
- the reason a non-obvious guard is there. If the reason is unknown, find it
  before deleting it.

A rewrite that silently drops an availability floor or a target membership is a
regression even when the new code is better.

## No upstream fingerprints

- No reference to Feather, ESign, AltStore, or any other fork — not in code, not
  in comments, not in file names, not in notes. First-party work stands alone.
- Every Swift file starts with exactly:

  ```swift
  //  <FileName>.swift
  //  VexSign
  ```

  Nothing precedes it, and no attribution or generator banner follows it.
- Committed fixtures are synthetic. Real UDIDs, certificates, provisioning
  profiles, Apple IDs, device serial numbers, and Anisette machine identifiers
  never enter the repository or a test bundle.

## Comment discipline

Comments explain what the code cannot: Mach-O and CMS byte offsets, ZIP
central-directory invariants, `SecKey` lifetime rules, a workaround for a
platform defect with a reference, an intentionally relaxed guarantee. Delete
comments that restate the next line, that narrate the edit, or that mark
sections. Public API gets doc comments that state preconditions and failure
modes; internals get a comment only when a competent reader would otherwise
have to reverse-engineer a constraint.

## Swift 6 concurrency

- Models are immutable `Sendable` value types. No reference types cross an
  isolation boundary unless they are `actor` instances or explicitly
  `@unchecked Sendable` with a documented invariant.
- UI state is `@Observable` and `@MainActor`. Views never own I/O.
- File, network, archive, ZIP-streaming, and signing work runs inside dedicated
  `actor` types. Unstructured `Task` use needs a lifetime: store the handle and
  cancel it, or justify why the work must outlive its owner.
- Long transfers are cancellable at suspension points and must leave no partial
  artifact behind on cancellation.

## Source roots and aliases

The ten synchronized roots under `VexSign/` are fixed:

`App`, `Features`, `DesignSystem`, `Shared`, `Services`, `Storage`,
`Networking`, `Security`, `System`, `Resources`.

Their existing subdirectories stay where they are; never nest one synchronized
root inside another, and never add a root outside this set. The root
`app-repo.json` is a generated alias — edit
`VexSign/Resources/Templates/app-repo.json` and run
`python3 Tools/Validation/repository-validation/sync_repo_aliases.py --write`.
Hand-editing the alias fails `sync_repo_aliases.py --check`.

## Dependency direction

- `Features/` depends on `Shared/` and `DesignSystem/` only.
- Every other collaborator — `Services/`, `Storage/`, `Security/`,
  `Networking/` — reaches a feature as an injected protocol port declared in
  `Shared/Protocols/`. A feature importing a concrete service, storage type, or
  database handle is an architecture violation, not a shortcut.
- Composition happens once, in `App/Composition`. No feature constructs its own
  dependency graph, and no singleton is introduced to avoid threading a port.
- A port describes intent in domain terms; it does not leak `URLSession`,
  `FileHandle`, `SQLite`, or `SecItem` types into a feature.

## Security, performance, privacy

- Duplicate an IPA with `clonefile(2)` on APFS for zero-copy staging; fall back
  to a streaming copy only when the destination volume differs.
- Every archive extraction validates the resolved destination against the
  extraction root before writing — no absolute paths, no `..` traversal, no
  symlink escapes, no unbounded expansion.
- Credentials live in the Keychain behind an access control that requires a
  hardware-bound key (Secure Enclave where present); never in `UserDefaults`,
  plists, logs, or a bundled database.
- Log through the redacting logger. Secrets, tokens, profile contents, and
  identifiers are emitted as `***REDACTED***`; a raw `print` of user data is a
  defect.
- Prefer streaming over whole-file buffers for signable payloads, and bound
  every in-memory collection that grows with archive or catalogue size.

## Verification artifacts

Change the smallest surface that satisfies the rule. Baselines under
`Tools/Validation/` are ratchets: they may shrink, never grow. Adding an entry
to one is allowed only with a comment explaining the constraint that forces it.
