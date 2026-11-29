#!/usr/bin/env bash
# fill.sh SRC DEST — copy SRC to DEST with this machine's values in place of the placeholders.
# DEST "-" prints to stdout. Placeholders (each wrapped in two @ signs): HOME, GITLAB_HOST, GITLAB_USER.
# HOME comes from your shell; the others from local.env beside this script (copy local.env.example).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
if [[ -f "$here/local.env" ]]; then
  set -a; source "$here/local.env"; set +a
fi
: "${GITLAB_HOST:?set GITLAB_HOST in $here/local.env (copy local.env.example)}"
: "${GITLAB_USER:?set GITLAB_USER in $here/local.env (copy local.env.example)}"
export HOME GITLAB_HOST GITLAB_USER
script='s/\@\@HOME\@\@/$ENV{HOME}/g; s/\@\@GITLAB_HOST\@\@/$ENV{GITLAB_HOST}/g; s/\@\@GITLAB_USER\@\@/$ENV{GITLAB_USER}/g'
if [[ "$2" == "-" ]]; then
  perl -pe "$script" "$1"
else
  perl -pe "$script" "$1" > "$2"
fi
