#!/usr/bin/env bash
# fill.sh SRC DEST — copy SRC to DEST with this machine's values in place of the placeholders.
#   SRC a file:   DEST is a file, or "-" to print to stdout.
#   SRC a folder: the whole folder is copied (file modes kept; __pycache__ and old SKILL-v*.md
#                 left out) with every file filled in, and DEST/.filled-copy marks the copy.
#                 An existing DEST is replaced only if it carries that mark; otherwise fill.sh stops.
# Placeholders (each wrapped in two @ signs): HOME, GITLAB_HOST, GITLAB_USER.
# HOME comes from your shell; the others from local.env beside this script (copy local.env.example).
# sync.sh fills everything it installs. instructions/settings.json is not installed by sync.sh:
# to use it, fill it first (./fill.sh instructions/settings.json <dest>) and merge by hand.
set -euo pipefail
if [[ $# -ne 2 ]]; then
  echo "usage: fill.sh SRC DEST   (DEST - prints a file to stdout)" >&2
  exit 2
fi
here="$(cd "$(dirname "$0")" && pwd)"
if [[ -f "$here/local.env" ]]; then
  set -a; source "$here/local.env"; set +a
fi
: "${GITLAB_HOST:?set GITLAB_HOST in $here/local.env (copy local.env.example)}"
: "${GITLAB_USER:?set GITLAB_USER in $here/local.env (copy local.env.example)}"
export HOME GITLAB_HOST GITLAB_USER
script='s/\@\@HOME\@\@/$ENV{HOME}/g; s/\@\@GITLAB_HOST\@\@/$ENV{GITLAB_HOST}/g; s/\@\@GITLAB_USER\@\@/$ENV{GITLAB_USER}/g'

if [[ -d "$1" ]]; then
  src="${1%/}" dest="${2%/}"
  if [[ -e "$dest" || -L "$dest" ]]; then
    if [[ -L "$dest" || ! -f "$dest/.filled-copy" ]]; then
      echo "fill.sh: $dest already exists and is not a filled copy; not replacing it" >&2
      exit 1
    fi
  fi
  # Build the copy beside DEST and swap it in only when complete, so a failure never leaves a
  # half-filled folder behind.
  tmp="$dest.filling.$$"
  trap 'rm -rf "$tmp"' EXIT
  rsync -a --exclude __pycache__ --exclude 'SKILL-v*.md' "$src/" "$tmp/"
  while IFS= read -r -d '' f; do
    chmod u+w "$f"
    perl -pe "$script" "$src/${f#"$tmp"/}" > "$f"   # writing in place keeps the copied mode
  done < <(find "$tmp" -type f -print0)
  touch "$tmp/.filled-copy"
  rm -rf "$dest"   # absent, or a filled copy (checked above)
  mv "$tmp" "$dest"
  trap - EXIT
elif [[ "$2" == "-" ]]; then
  perl -pe "$script" "$1"
else
  # Writing DEST empties it first, so DEST must not be SRC (or a link to it).
  if [[ "$1" -ef "$2" ]]; then
    echo "fill.sh: SRC and DEST are the same file" >&2
    exit 1
  fi
  perl -pe "$script" "$1" > "$2"
fi
