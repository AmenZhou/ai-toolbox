#!/usr/bin/env bash
# PostToolUse hook on AskUserQuestion: append one JSON line per answered question to the owner-answers
# log (SA-9, SA-10). Never fails the tool call: any problem exits 0 and writes nothing (SA-11).
# Stored per line: ts, session, cwd, header, question, answer, notes. Option descriptions are never stored.
LOG="${OWNER_ANSWERS_LOG:-$HOME/apps/ai-console/logs/owner-answers.jsonl}"

command -v jq >/dev/null 2>&1 || exit 0
in="$(cat 2>/dev/null)"
[ -n "$in" ] || exit 0

lines="$(printf '%s' "$in" | jq -c --arg ts "$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
  (.tool_response.questions // []) as $qs
  | (.tool_response.annotations // {}) as $an
  | (.session_id // "") as $s
  | (.cwd // "") as $c
  | ((.tool_response.answers // null) | if type == "object" then to_entries[] else empty end)
  | .key as $q
  | {ts: $ts, session: $s, cwd: $c,
     header: ([$qs[]? | select(.question == $q) | .header] | first // ""),
     question: $q, answer: (.value | tostring),
     notes: ($an[$q].notes? // "")}' 2>/dev/null)" || exit 0
[ -n "$lines" ] || exit 0

( umask 077; mkdir -p "$(dirname "$LOG")" ) 2>/dev/null || exit 0
if [ ! -e "$LOG" ]; then
  ( umask 077; : >> "$LOG" ) 2>/dev/null || exit 0
  chmod 600 "$LOG" 2>/dev/null
fi
printf '%s\n' "$lines" >> "$LOG" 2>/dev/null
exit 0
