# Engineering conventions

Use a Conventional Commit subject with a scope and an imperative summary, followed by a blank line and technical bullet points. Keep the subject at most 72 characters. Commits in this repository use `iyanmahbub <iyanmahbub@users.noreply.github.com>` for author and committer. Do not include attribution trailers or prohibited terminology in commit messages.

Enable the repository hooks with `git config core.hooksPath .githooks`. The hooks validate commit metadata and message structure and run `make verify` and `git diff --check` before commits and pushes. These local checks do not replace Xcode builds or device testing.
