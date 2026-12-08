#!/usr/bin/env bash
# ask-stats.sh [days]  (default 7): weekly numbers for the self-answer gate (SA-25, SA-26). Read-only.
# Inputs: ASK_GATE_LOG (gate log), OWNER_ANSWERS_LOG (answers log), ASK_STATS_NOW (epoch seconds, for tests).
GLOG="${ASK_GATE_LOG:-$HOME/apps/ai-console/logs/ask-gate.log}"
ALOG="${OWNER_ANSWERS_LOG:-$HOME/apps/ai-console/logs/owner-answers.jsonl}"
days="${1:-7}"
now="${ASK_STATS_NOW:-$(date +%s)}"

if [ ! -f "$GLOG" ] || ! command -v jq >/dev/null 2>&1; then
  echo "no data"
  exit 0
fi

# ISO UTC times sort as text, so the window is a plain string comparison against the cutoff.
cut=$(( now - days * 86400 ))
cutoff="$(date -u -r "$cut" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d "@$cut" +%Y-%m-%dT%H:%M:%SZ)"

awk -F'\t' -v c="$cutoff" '
  $1 >= c { n++; d[$3]++ }
  END {
    printf "asks %d\ndenied-once %d\nre-asked %d\nhard-gate %d\nowner-gate %d\nchecked %d\n",
      n, d["deny-first"], d["allow-second"], d["allow-hard"], d["allow-owner-gate"], d["allow-checked"]
  }' "$GLOG"

if [ -f "$ALOG" ]; then
  jq -rs --arg c "$cutoff" '
    map(select(.ts >= $c)) as $a
    | def rec: (.answer | test("\\(Recommended\\)$"));
      if ($a | length) == 0 then "recommended n/a (no answers)"
      else "recommended \(100 * ([$a[] | select(rec)] | length) / ($a | length) | round)%",
           "header answered recommended",
           ($a | group_by(.header)[]
             | "\(.[0].header | if . == "" then "(none)" else . end) \(length) \(100 * ([.[] | select(rec)] | length) / length | round)%")
      end' "$ALOG" 2>/dev/null
else
  echo "recommended n/a (no answers)"
fi
exit 0
