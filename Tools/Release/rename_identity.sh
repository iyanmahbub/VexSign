#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 2 ]; then
  echo "Usage: $0 <old_owner> <new_owner> [old_repo] [new_repo]"
  exit 1
fi

OLD_OWNER="$1"
NEW_OWNER="$2"
OLD_REPO="${3:-VexSign}"
NEW_REPO="${4:-VexSign}"

python3 - "$OLD_OWNER" "$NEW_OWNER" "$OLD_REPO" "$NEW_REPO" <<'PY'
import pathlib, sys

old_owner, new_owner, old_repo, new_repo = sys.argv[1:5]
roots = [
    pathlib.Path("README.md"),
    pathlib.Path("app-repo.json"),
    pathlib.Path("SECURITY.md"),
    pathlib.Path("CONTRIBUTING.md"),
    pathlib.Path("CONVENTIONS.md"),
    pathlib.Path(".github/CODEOWNERS"),
    pathlib.Path("Docs"),
    pathlib.Path("VexSign/Resources/Templates"),
]

files = []
for r in roots:
    if r.is_file():
        files.append(r)
    elif r.is_dir():
        files.extend(p for p in r.rglob("*") if p.is_file())

count = 0
for f in files:
    try:
        txt = f.read_text(encoding="utf-8")
    except UnicodeDecodeError:
        continue
    new_txt = txt.replace(f"{old_owner}/{old_repo}", f"{new_owner}/{new_repo}")
    new_txt = new_txt.replace(old_owner, new_owner)
    if new_txt != txt:
        f.write_text(new_txt, encoding="utf-8")
        count += 1
print(f"Updated {count} file(s).")
PY
