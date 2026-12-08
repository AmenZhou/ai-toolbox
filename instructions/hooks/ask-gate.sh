#!/usr/bin/env bash
# PreToolUse hook on AskUserQuestion: the self-answer gate (C1). Replaces the silent
# wiki-research-gate.sh. Design notes are kept outside this repo.
# Precedence, first match wins: owner-gate, hard-gate, checked, allow-second, cooldown, deny-first.
# Fails open: only deny() may leave with status 2; the EXIT trap turns every other exit into 0.
# Overrides for tests: ASK_GATE_STATE, ASK_GATE_LOG, ASK_GATE_NOW (epoch seconds), ASK_GATE_TEST_FAIL=1.
STATE="${ASK_GATE_STATE:-$HOME/apps/ai-console/tmp/ask-gate-seen.txt}"
LOG="${ASK_GATE_LOG:-$HOME/apps/ai-console/logs/ask-gate.log}"

# Word lists (SA-14, SA-45). Matched by jq test(RE; "ix"): case-insensitive, whitespace ignored,
# so a literal space is written [ ]. The [owner-gate] marker is the real protection; this is the net.
HARD_RE='
  \bgo\b | go[ ]auto | go-gate
  | \bdelet | \bremov | \brm\b | \bmv\b | \bmov(e|ing)\b | overwrit | \bdrop\b | discard | \bwipe | \bforce | \breset\b
  | get[ ]rid | \btidy | clean[ ]?up | \bprun | \bpurg | \berase | \btrash | \barchiv | uninstall | \brevert | roll[ ]?back | \bkill\b
  | \bpush | \bpublish | \bdeploy | \bmerg | \bcommit | \bsend\b | \bemail | \bpost\b | \bupload | \bship\b
  | \bPR\b | \bMR\b | pull[ ]request | merge[ ]request | \bshar(e|ing)\b | \bpublic\b
  | kubectl | \bhelm\b
  | \bmoney | \bspend | \bbudget | cost[ ]over | \bprice | \bpay | \busd\b | \bdollars?\b | € | \beur\b | \$[ ]?[0-9] | billing | \bcharge | quota
  | \bprivacy | \blegal | \bcredential | \bsecret | \bpassword | \bPII\b | personal[ ]data | api[ ]key | phone[ ]number
  | sensitive | confidential | consent | gdpr | \bprivate\b
  | \bapprov | sign-?off | your[ ]yes | \bspec[ ]approval | final[ ]look | owner[ ]review | \byour[ ]look | look(s)?[ ]right | \byour[ ]review | interview[ ]me
  | happy[ ]with | as[ ]written | \baccept[ ]the
  | \bexecut | kick[ ]off | \bproceed
  | \breplac | \brenam | \brewrit | \brestart | terraform | \bprod(uction)?\b
  | \bpurchas | \bsubscri | \bpaid\b | \bbuy\b | \blaunch
'
STRONG_RE='delet | \bpush | publish | kubectl | privacy | credential | password | secret'

DENY_TEXT='Before asking the owner, look the answer up yourself, in this order: conversation, task file, specs, owner-answers log, memory, wiki, code.
Ask only if it is critical: only the owner can decide it, or a wrong guess is costly or hard to undo, or the answers lead to very different work.
If you found the answer, act on it and note it in your next report as decided: X (source: Y). If the question is critical, ask again.
Never self-answer a question about go, approval, owner review, delete or overwrite, push, publish, share, deploy, money or privacy: ask again with `[owner-gate]`.
The same goes for a decision the owner said they want to make, an interview question and a template human step: ask again with `[owner-gate]`.
Ways through: ask again with __REASK__, or start the question with `Checked:` and what you checked, or use `[owner-gate]` for a question the owner must see.'

DENIED=0
DECIDED=""
SESSION=""
HEADER=""
KEY=""
NOW="${ASK_GATE_NOW:-$(date +%s 2>/dev/null)}"

iso() { date -u -r "$1" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d "@$1" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null; }

# One tab-separated line: time, session, decision, header, key. Never fails the hook.
log() {
  ( umask 077; mkdir -p "$(dirname "$LOG")" && printf '%s\t%s\t%s\t%s\t%s\n' "$(iso "$NOW")" "$SESSION" "$1" "$HEADER" "$KEY" >> "$LOG" ) 2>/dev/null
  return 0
}
allow() { DECIDED=1; log "$1"; exit 0; }
deny() {
  DENIED=1
  printf '%s\n' "$1" >&2
  exit 2
}
trap 'if [ "$DENIED" != 1 ]; then [ -n "$DECIDED" ] || log fail-open; exit 0; fi' EXIT

command -v jq >/dev/null 2>&1 || exit 0
in="$(cat 2>/dev/null)"
[ -n "$in" ] || exit 0

parsed="$(printf '%s' "$in" | jq -r --arg hard "$HARD_RE" --arg strong "$STRONG_RE" '
  def clean: tostring | gsub("[\t\n\r]"; "");
  def norm: gsub("\\s+"; " ") | gsub("^ +| +$"; "") | ascii_downcase;
  (.tool_input.questions) as $qs
  | if ($qs | type) != "array" or ($qs | length) == 0 then error("no questions") else . end
  | ([$qs[] | ((.header // "") | tostring), ((.question // "") | tostring),
      ((.options // [])[]? | select(type == "object") | (.label // "") | tostring)]) as $main
  | ([$qs[] | (.options // [])[]? | select(type == "object") | (.description // "") | tostring]) as $desc
  | (($qs[0].header // "") | tostring | norm) as $h0
  | [ ([$main[], $desc[]] | any(test("\\[owner-gate\\]"; "i"))),
      (($main | any(test($hard; "ix"))) or ($desc | any(test($strong; "ix")))),
      ([$qs[] | (.question // "") | tostring] | any(test("checked:"; "i"))),
      ("x" + ((.session_id // "") | clean)),
      ("x" + (($qs[0].header // "") | clean)),
      ("x" + (if $h0 != "" then $h0 else (($qs[0].question // "") | tostring | norm) end))
    ] | map(tostring) | join("\t")' 2>/dev/null)" || exit 0
[ -n "$parsed" ] || exit 0

# Split on tabs with parameter expansion (a here-document writes a temp file on bash 3.2).
# A good parse has 6 fields: true/false first, "x"-prefixed session and source. Anything else fails open.
f_owner="${parsed%%$'\t'*}"; rest="${parsed#*$'\t'}"
f_hard="${rest%%$'\t'*}"; rest="${rest#*$'\t'}"
f_checked="${rest%%$'\t'*}"; rest="${rest#*$'\t'}"
f_session="${rest%%$'\t'*}"; rest="${rest#*$'\t'}"
f_header="${rest%%$'\t'*}"; f_src="${rest#*$'\t'}"
case "$f_owner" in true|false) ;; *) exit 0 ;; esac
case "$f_session" in x*) ;; *) exit 0 ;; esac
case "$f_src" in x*) ;; *) exit 0 ;; esac
SESSION="${f_session#x}"
HEADER="${f_header#x}"
KEY="$(printf '%s' "${f_src#x}" | shasum 2>/dev/null | cut -c1-12)"
[ -n "$KEY" ] || exit 0

if [ "${ASK_GATE_TEST_FAIL:-}" = 1 ]; then exit 1; fi

[ "$f_owner" = true ] && allow allow-owner-gate
[ "$f_hard" = true ] && allow allow-hard
[ "$f_checked" = true ] && allow allow-checked

# State lines: session TAB key TAB epoch (one per denied question; never pruned, expiry checked here).
if awk -F'\t' -v s="$SESSION" -v k="$KEY" -v n="$NOW" '$1==s && $2==k && n-$3<=1800 {f=1} END{exit !f}' "$STATE" 2>/dev/null; then
  allow allow-second
fi
if awk -F'\t' -v s="$SESSION" -v n="$NOW" '$1==s && n-$3<=600 {f=1} END{exit !f}' "$STATE" 2>/dev/null; then
  allow allow-cooldown
fi

# Write the key first; deny only if that worked, so a broken state file never blocks a question.
if ! ( umask 077; mkdir -p "$(dirname "$STATE")" && printf '%s\t%s\t%s\n' "$SESSION" "$KEY" "$NOW" >> "$STATE" ) 2>/dev/null; then
  allow fail-open
fi
DECIDED=1
log deny-first
if [ -n "$HEADER" ]; then
  reask="the header \`$HEADER\` (printed verbatim)"
else
  reask="the same question text"
fi
# No ${var/pat/rep} here: bash 5.2+ treats & and \ in the replacement specially.
deny "${DENY_TEXT%%__REASK__*}${reask}${DENY_TEXT#*__REASK__}"
