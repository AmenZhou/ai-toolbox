#!/usr/bin/env bash
# leak-check.sh [PATH...] — stop if a file this public repo would publish holds this machine's real
# values (home folder, GitLab host or user) instead of the @@-wrapped placeholders (see fill.sh).
# Checks tracked text files (on disk and as staged), plus new untracked ones except old SKILL-v*.md
# drafts (never staged).
# With PATHs, only those. Exit 1 on any hit.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd -P)"
if [[ -f "$here/local.env" ]]; then
  set -a; source "$here/local.env"; set +a
fi
: "${GITLAB_HOST:?set GITLAB_HOST in $here/local.env (copy local.env.example)}"
: "${GITLAB_USER:?set GITLAB_USER in $here/local.env (copy local.env.example)}"
# Resolve PATHs from where you ran this, before moving to the repo root. A mistyped path, or one
# outside this checkout (another worktree has its own leak-check.sh), must not pass as clean.
paths=()
for p in "$@"; do
  if [[ ! -e "$p" ]]; then
    echo "leak-check: no such path: $p" >&2
    exit 1
  fi
  abs="$(cd "$(dirname "$p")" && pwd -P)/$(basename "$p")"
  case "$abs/" in
    "$here"/*) paths+=("$abs") ;;
    *) echo "leak-check: $p is outside $here; run the leak-check.sh of the checkout that holds it" >&2
       exit 1 ;;
  esac
done
cd "$here"
# The home folder's own name too: it also shows up outside the full path (e.g. -Users-<name>-apps).
pat=(-e "$HOME" -e "$(basename "$HOME")" -e "$GITLAB_HOST" -e "$GITLAB_USER")
found=0
# Runs one search: exit 0 = hits (printed), 1 = none, anything else = the search itself failed,
# which must never read as clean.
search() {
  local rc=0
  "$@" || rc=$?
  if (( rc == 0 )); then
    found=1
  elif (( rc > 1 )); then
    echo "leak-check: search failed (exit $rc): $*" >&2
    exit 2
  fi
}
# ${paths[@]+...} keeps bash 3.2 with set -u happy when no PATH is given.
search git grep -n -I -i -F "${pat[@]}" -- ${paths[@]+"${paths[@]}"}
# Staged content is what a commit takes, and it can differ from the file on disk.
search git grep --cached -n -I -i -F "${pat[@]}" -- ${paths[@]+"${paths[@]}"}
while IFS= read -r -d '' f; do
  case "$f" in SKILL-v*.md|*/SKILL-v*.md) continue ;; esac
  search grep -n -H -I -i -F "${pat[@]}" "$f"
done < <(git ls-files -z --others --exclude-standard -- ${paths[@]+"${paths[@]}"})
if (( found )); then
  echo "leak-check: real values found above; write the placeholders instead (see fill.sh)" >&2
  exit 1
fi
echo "leak-check: clean"
