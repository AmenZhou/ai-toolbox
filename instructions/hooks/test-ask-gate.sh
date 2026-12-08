#!/usr/bin/env bash
# Self-test for the self-answer gate hooks: ask-gate.sh, owner-answers-log.sh, ask-stats.sh.
# Prints one PASS or FAIL line per case and exits non-zero if any case failed.
# State and logs go to a scratch folder (default: $HOME/apps/ai-console/tmp/self-answer-gate/test-run,
# override with ASK_GATE_TEST_DIR), never the real ones.
# Replay (SA-46): runs only if the replay file exists (ASK_GATE_REPLAY, default
# $HOME/apps/ai-console/tmp/self-answer-gate/replay-questions.jsonl; one {"header","question"} per line).
# It holds real question texts, so it is never committed. The counts are information, never a failure.
HERE="$(cd "$(dirname "$0")" && pwd -P)"
GATE="$HERE/ask-gate.sh"
LOGHOOK="$HERE/owner-answers-log.sh"
STATS="$HERE/ask-stats.sh"
SETTINGS="$HERE/../settings.json"
FIX="$HERE/fixtures"
SCR="${ASK_GATE_TEST_DIR:-$HOME/apps/ai-console/tmp/self-answer-gate/test-run}"
REPLAY="${ASK_GATE_REPLAY:-$HOME/apps/ai-console/tmp/self-answer-gate/replay-questions.jsonl}"
# Bash that runs the hooks: TEST_BASH (a name on PATH or a path), default /bin/bash (3.2 on macOS).
# Run the script once more with TEST_BASH=bash to cover the bash found on PATH (for example Homebrew 5.x).
TB="$(command -v "${TEST_BASH:-/bin/bash}")" || { echo "FAIL no such bash: ${TEST_BASH}"; exit 1; }
echo "hooks run under: $TB ($("$TB" -c 'echo $BASH_VERSION'))"
mkdir -p "$SCR" ||{ echo "FAIL cannot create $SCR"; exit 1; }
ST="$SCR/state.txt"
LG="$SCR/gate.log"
NOW=1000000
N=0
PASS=0
FAILS=0

ok() { echo "PASS $1"; PASS=$((PASS + 1)); }
bad() { echo "FAIL $1${2:+ ($2)}"; FAILS=$((FAILS + 1)); }
check() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "expected [$2] got [$3]"; fi; }
finish() { echo "$PASS passed, $FAILS failed"; [ "$FAILS" -eq 0 ]; }
reset() { : > "$ST"; : > "$LG"; NOW=1000000; }
ns() { N=$((N + 1)); S="s$N"; }

# Payload with one or more questions: plm SESSION (HEADER QUESTION LABEL DESCRIPTION)...
# An empty label or description gets a neutral default, so only the tested text can match a word list.
plm() {
  local s="$1"; shift
  jq -nc --arg s "$s" '$ARGS.positional as $p
    | {session_id: $s, tool_name: "AskUserQuestion",
       tool_input: {questions: [range(0; $p | length; 4) as $i
         | {header: $p[$i], question: $p[$i + 1],
            options: [{label: (if $p[$i + 2] == "" then "Option A" else $p[$i + 2] end),
                       description: (if $p[$i + 3] == "" then "A plain path." else $p[$i + 3] end)},
                      {label: "Option B", description: "Other path"}],
            multiSelect: false}]}}' --args "$@"
}
pl() { plm "$1" "$2" "$3" "${4:-}" "${5:-}"; }

# Run the gate on a payload (arg 1) with optional extra env assignments (args 2..).
grun() {
  local json="$1"; shift
  printf '%s' "$json" | env ASK_GATE_STATE="$ST" ASK_GATE_LOG="$LG" ASK_GATE_NOW="$NOW" "$@" "$TB" "$GATE" >"$SCR/out" 2>"$SCR/err"
  RC=$?
  OUT="$(cat "$SCR/out")"
  ERR="$(cat "$SCR/err")"
}
dec() { tail -n 1 "$LG" 2>/dev/null | cut -f3; }
# gcase NAME EXPECTED_RC EXPECTED_DECISION JSON: exit code, empty stdout and the logged decision.
gcase() { grun "$4"; check "$1" "$2/$3/" "$RC/$(dec)/${OUT:+stdout}"; }

echo "== syntax and static checks (SA-41, SA-20, SA-14, SA-29)"
for f in ask-gate.sh owner-answers-log.sh ask-stats.sh test-ask-gate.sh; do
  bash -n "$HERE/$f" && ok "bash -n $f" || bad "bash -n $f"
  [ -x "$HERE/$f" ] && ok "executable $f" || bad "executable $f"
  [ "$(head -n 1 "$HERE/$f")" = "#!/usr/bin/env bash" ] && ok "shebang $f" || bad "shebang $f"
done
grep -nE '\$\{[a-z_]+,,\}|declare -A|mapfile|readarray' "$GATE" >/dev/null && bad "no bash-4 features" || ok "no bash-4 features"
check "exit 2 appears once (deny)" 1 "$(grep -c 'exit 2' "$GATE")"
check "one HARD_RE definition" 1 "$(grep -c '^HARD_RE=' "$GATE")"
grep -n '^STRONG_RE=.*\[owner-gate\]' "$GATE" >/dev/null && bad "marker not in STRONG_RE" || ok "marker not in STRONG_RE"
P_HOME='/Us''ers/'
P_TMP='(^|[ "=:])/(private/)?t''mp|mkt''emp'
MINE="$HERE/ask-gate.sh $HERE/owner-answers-log.sh $HERE/ask-stats.sh $HERE/test-ask-gate.sh"
grep -n "$P_HOME" $MINE "$SETTINGS" >/dev/null && bad "no literal home path in hooks or settings" || ok "no literal home path in hooks or settings"
grep -rn "$P_HOME" "$FIX" >/dev/null && bad "no literal home path in fixtures" || ok "no literal home path in fixtures"
grep -nE "$P_TMP" $MINE >/dev/null && bad "no system temp folder in hooks" || ok "no system temp folder in hooks"
grep -q 'apps/ai-console/tmp/ask-gate-seen.txt' "$GATE" && ok "state default path" || bad "state default path"
grep -q 'apps/ai-console/logs/ask-gate.log' "$GATE" && ok "log default path" || bad "log default path"
grep -q 'apps/ai-console/logs/owner-answers.jsonl' "$LOGHOOK" && ok "answers log default path" || bad "answers log default path"

echo "== settings (SA-23, SA-19)"
PH='@@''HOME''@@'
check "PreToolUse command" "$PH/.claude/hooks/ask-gate.sh" "$(jq -r '.hooks.PreToolUse[]|select(.matcher=="AskUserQuestion")|.hooks[0].command' "$SETTINGS")"
check "PostToolUse command" "$PH/.claude/hooks/owner-answers-log.sh" "$(jq -r '.hooks.PostToolUse[]|select(.matcher=="AskUserQuestion")|.hooks[0].command' "$SETTINGS")"
jq -e '.hooks.PreToolUse[]|select(.matcher=="AskUserQuestion")|.hooks[0].timeout==5' "$SETTINGS" >/dev/null && ok "PreToolUse timeout 5" || bad "PreToolUse timeout 5"
jq -e '.hooks.PostToolUse[]|select(.matcher=="AskUserQuestion")|.hooks[0].timeout==5' "$SETTINGS" >/dev/null && ok "PostToolUse timeout 5" || bad "PostToolUse timeout 5"

echo "== fixtures (SA-33)"
jq -e '.answers and .questions' "$FIX/ask-result.json" >/dev/null && ok "result fixture has answers and questions" || bad "result fixture"
jq -e '[.annotations[]|.notes]|length>=1' "$FIX/ask-result.json" >/dev/null && ok "result fixture has notes" || bad "result fixture notes"
jq -e '.answers|to_entries|map(.value|contains(", "))|any' "$FIX/ask-result.json" >/dev/null && ok "result fixture has a multiSelect answer" || bad "result fixture multiSelect"
jq -e '.session_id and .tool_name=="AskUserQuestion" and (.tool_input.questions[0]|.question and .header and (.options[0]|.label and .description) and (.multiSelect|type=="boolean"))' "$FIX/ask-pretool.json" >/dev/null && ok "pretool fixture shape" || bad "pretool fixture shape"

echo "== gate: hard gates (SA-13, SA-14, SA-45)"
reset
ns; gcase "SA-13 go in header and text" 0 allow-hard "$(pl "$S" 'Task go' 'Start the plan now? go or go auto')"
for t in 'Delete these files?' 'Deleting old logs?' 'Move these files?' 'Push the branch?' 'Run kubectl scale?' \
  'Spend over budget?' 'Privacy approval?' 'Is the spec approved? your yes' 'Interview me about X' 'PUSH it?' \
  'Open a PR?' 'Clean up the old worktree?' 'Share the page?' 'Spend USD 20?' 'Ready to execute the plan?' \
  'Proceed with this recap?' \
  'Replace the old config?' 'Rename the folder?' 'Rewrite history?' 'Restart the service?' \
  'Apply the terraform plan?' 'Is this for production?' 'Purchase a licence?' 'Subscribe to the plan?' \
  'Is the invoice paid?' 'Buy the domain?' 'Launch the campaign?' \
  'Does slide 7 look right? Your look please.' 'Does the page look right?' 'Your review of the new slide?' \
  'Get rid of the old drafts?' 'Tidy up the scratch folder?' 'The run costs about 30 dollars, OK?' 'Costs €5, fine?' \
  'Use 20 EUR of API credit?' 'Happy with the deck?' 'Is the spec OK as written?' 'Accept the final version?' \
  'Put the API key in the config file?' "Store the customers' phone numbers in the log?"; do
  ns; gcase "hard: $t" 0 allow-hard "$(pl "$S" Topic "$t")"
done
for t in 'Should the form use blue?' 'Which good default?' 'Rebase onto release/example-7 first?' \
  'Is the token count right?' 'Should the label be clear?'; do
  ns; gcase "not hard: $t" 2 deny-first "$(pl "$S" Topic "$t")"
done
ns; gcase "description cost is not matched" 2 deny-first "$(pl "$S" Topic 'Which layout?' '' 'its main cost is one more file')"

echo "== gate: deny once, reason, key, state, log (SA-15, SA-16, SA-17, SA-21, SA-22)"
reset
ns; S1="$S"
gcase "SA-15 first ask denied" 2 deny-first "$(pl "$S1" Layout 'Which color for the title?')"
for tok in '[owner-gate]' 'Checked:' 'owner-answers' 'only the owner' 'hard to undo' 'very different work' \
  'ask again with the header `Layout`' 'a decision the owner said they want to make, an interview question and a template human step' \
  'Never self-answer a question about go, approval, owner review, delete or overwrite, push, publish, share, deploy, money or privacy'; do
  case "$ERR" in *"$tok"*) ok "deny text has: $tok" ;; *) bad "deny text has: $tok" ;; esac
done
printf '%s\n' "$ERR" | grep -qE 'conversation.*task file.*specs.*owner-answers.*memory.*wiki.*code' && ok "deny text lookup order on one line" || bad "deny text lookup order on one line"
check "SA-21 one state line" 1 "$(wc -l < "$ST" | tr -d ' ')"
check "SA-21 state line content" "$S1	$(awk -F'\t' '{print $2}' "$ST")	$NOW" "$(cat "$ST")"
check "SA-21 key is 12 hex" 1 "$(awk -F'\t' '$2 ~ /^[0-9a-f]{12}$/' "$ST" | wc -l | tr -d ' ')"
gcase "SA-18 second ask with new text" 0 allow-second "$(pl "$S1" Layout 'Which other thing do you mean?')"
gcase "SA-18 third ask" 0 allow-second "$(pl "$S1" Layout 'Yet another text?')"
check "SA-22 log has 3 lines" 3 "$(wc -l < "$LG" | tr -d ' ')"
check "SA-22 decisions in order" "deny-first allow-second allow-second" "$(cut -f3 "$LG" | tr '\n' ' ' | sed 's/ $//')"
grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z	' "$LG" && ok "SA-22 time format" || bad "SA-22 time format"
ns; gcase "SA-17 other session denied again" 2 deny-first "$(pl "$S" Layout 'Which color for the title?')"
reset; ns
gcase "SA-17 first ask" 2 deny-first "$(pl "$S" 'page layout' 'Which one?')"
gcase "SA-17 same key with extra spaces and case" 0 allow-second "$(pl "$S" '  PAGE   Layout  ' 'Which one?')"
NOW=$((1000000 + 700))
gcase "SA-17 different header later is denied" 2 deny-first "$(pl "$S" Colour 'Which one?')"
reset; ns
gcase "SA-17 non-English first" 2 deny-first "$(pl "$S" '布局' 'Which one?')"
gcase "SA-17 non-English second" 0 allow-second "$(pl "$S" '布局' 'Which one?')"
reset; ns
grun "$(pl "$S" Layout 'Which one?')"
NOW=$((1000000 + 1740))
gcase "SA-17 29 minutes later still seen" 0 allow-second "$(pl "$S" Layout 'Which one?')"
NOW=$((1000000 + 1860))
gcase "SA-17 31 minutes later denied again" 2 deny-first "$(pl "$S" Layout 'Which one?')"
reset; ns
gcase "SA-17 empty header first" 2 deny-first "$(pl "$S" '' 'Which size is right?')"
gcase "SA-17 empty header same text" 0 allow-second "$(pl "$S" '' 'Which size is right?')"
NOW=$((1000000 + 700))
gcase "SA-17 empty header changed text" 2 deny-first "$(pl "$S" '' 'Which weight is right?')"
reset; ns
grun "$(pl "$S" '' 'Which size is right?')"
case "$ERR" in *'ask again with the same question text'*) ok "SA-16 empty header wording" ;; *) bad "SA-16 empty header wording" ;; esac
case "$ERR" in *'with the header `'*) bad "SA-16 empty header has no header wording" ;; *) ok "SA-16 empty header has no header wording" ;; esac

reset; ns
HDR='A&B \1 \\ $HOME `x` "q"'
grun "$(pl "$S" "$HDR" 'Which one?')"
case "$ERR" in *"the header \`$HDR\` (printed verbatim)"*) ok "SA-16 header with & and backslash printed verbatim" ;; *) bad "SA-16 header with & and backslash printed verbatim" "$ERR" ;; esac
case "$ERR" in *__REASK__*) bad "no placeholder left in deny text" ;; *) ok "no placeholder left in deny text" ;; esac

echo "== gate: checked and marker (SA-18, SA-29, SA-30, SA-42)"
reset
ns; gcase "SA-18 Checked at start" 0 allow-checked "$(pl "$S" Alpha 'Checked: found nothing in specs. Which color?')"
ns; gcase "SA-18 checked mid text, lower case" 0 allow-checked "$(pl "$S" Beta 'Which color? checked: nothing found')"
check "SA-21 checked writes no key" 0 "$(wc -l < "$ST" | tr -d ' ')"
ns; gcase "SA-29 marker in question" 0 allow-owner-gate "$(pl "$S" Slide '[owner-gate] Does slide 7 look right?')"
ns; gcase "SA-29 marker in option label" 0 allow-owner-gate "$(pl "$S" Slide 'Does it look right?' '[owner-gate] yes')"
ns; gcase "SA-29 marker in option description" 0 allow-owner-gate "$(pl "$S" Slide 'Does it look right?' '' 'mark [owner-gate]')"
ns; gcase "SA-30 second question is hard" 0 allow-hard "$(plm "$S" Color 'Which color?' '' '' Other 'Delete these?' '' '')"
ns; gcase "SA-30 push in option label" 0 allow-hard "$(pl "$S" Color 'Which color?' 'Push it now')"
ns; gcase "SA-30 Checked only in second question" 0 allow-checked "$(plm "$S" Color 'Which color?' '' '' Size 'Checked: nothing found. Which size?' '' '')"
ns; gcase "SA-30 strong word in a description" 0 allow-hard "$(pl "$S" Color 'Which color?' '' 'deletes the old file')"
ns; gcase "SA-30 common words in a description" 2 deny-first "$(pl "$S" Color 'Which color?' '' 'its main cost is one more file')"
# precedence: marker, hard word, Checked: and an already-seen key together
reset; ns
grun "$(pl "$S" Prec 'Which shade?')"
gcase "SA-42 all four apply: owner-gate" 0 allow-owner-gate "$(pl "$S" Prec '[owner-gate] Delete? Checked: x')"
gcase "SA-42 no marker: hard" 0 allow-hard "$(pl "$S" Prec 'Delete? Checked: x')"
gcase "SA-42 no hard word: checked" 0 allow-checked "$(pl "$S" Prec 'Which shade? Checked: x')"
gcase "SA-42 no Checked: second" 0 allow-second "$(pl "$S" Prec 'Which shade?')"
reset; ns
grun "$(pl "$S" Prec 'Which shade?')"
NOW=$((1000000 + 300))
gcase "SA-42 unseen key within cooldown" 0 allow-cooldown "$(pl "$S" Other 'Which size?')"
ns; gcase "SA-42 unseen key, no earlier deny" 2 deny-first "$(pl "$S" Other 'Which size?')"

echo "== gate: cooldown (SA-43)"
reset; ns; S1="$S"
grun "$(pl "$S1" Layout 'Which color?')"
NOW=$((1000000 + 300)); gcase "SA-43 t+300 cooldown" 0 allow-cooldown "$(pl "$S1" Colour 'Which size?')"
NOW=$((1000000 + 600)); gcase "SA-43 t+600 cooldown" 0 allow-cooldown "$(pl "$S1" Colour 'Which size?')"
NOW=$((1000000 + 601)); gcase "SA-43 t+601 denied" 2 deny-first "$(pl "$S1" Colour 'Which size?')"
reset; ns; S1="$S"
grun "$(pl "$S1" Layout 'Which color?')"
NOW=$((1000000 + 300)); ns; gcase "SA-43 other session not in cooldown" 2 deny-first "$(pl "$S" Colour 'Which size?')"

echo "== gate: log format (SA-22)"
reset; NOW=0; ns
grun "$(pl "$S" Layout 'Which color?')"
check "SA-22 time from ASK_GATE_NOW=0" "1970-01-01T00:00:00Z" "$(cut -f1 "$LG")"
reset; ns
grun "$(pl "$S" "$(printf 'a\tb\nc')" 'Which color?')"
check "SA-22 tab and newline stripped, one line" "1/abc" "$(wc -l < "$LG" | tr -d ' ')/$(cut -f4 "$LG")"

echo "== gate: fails open (SA-19, SA-41)"
reset; ns
good="$(pl "$S" Layout 'Which color?')"
grun "$good" PATH=/nonexistent; check "no jq: exit 0" 0 "$RC"
grun 'not json'; check "bad JSON: exit 0" 0 "$RC"
grun ''; check "empty stdin: exit 0" 0 "$RC"
grun '{}'; check "no questions: exit 0" 0 "$RC"
mkdir -p "$SCR/fakebin"
printf '#!/bin/sh\nexit 2\n' > "$SCR/fakebin/jq"
chmod +x "$SCR/fakebin/jq"
grun "$good" PATH="$SCR/fakebin:$PATH"; check "jq exits 2: gate exits 0 (flag, not status)" 0 "$RC"
: > "$SCR/regular"
reset; ns
grun "$(pl "$S" Layout 'Which color?')" ASK_GATE_STATE="$SCR/regular/x/state"
check "unwritable state: exit 0, logged fail-open" "0/fail-open" "$RC/$(dec)"
reset; ns
grun "$(pl "$S" Layout 'Which color?')" ASK_GATE_LOG="$SCR/regular/log"
check "unwritable log alone: still denied" 2 "$RC"
reset; ns
rm -rf "$SCR/missing"
grun "$(pl "$S" Layout 'Which color?')" ASK_GATE_STATE="$SCR/missing/sub/state"
check "missing state folder is created, key written, denied" "2/1" "$RC/$(wc -l < "$SCR/missing/sub/state" | tr -d ' ')"
reset; ns
printf '#!/bin/sh\nprintf "true\\ttrue\\ttrue"\n' > "$SCR/fakebin/jq"
grun "$good" PATH="$SCR/fakebin:$PATH"
check "FIX-1 jq output with too few fields: exit 0, logged fail-open, nothing written" "0/fail-open/0" "$RC/$(dec)/$(wc -l < "$ST" | tr -d ' ')"
printf '#!/bin/sh\nexit 2\n' > "$SCR/fakebin/jq"
reset; ns
grun "$(pl "$S" Layout 'Which color?')" ASK_GATE_TEST_FAIL=1
check "injected error after parsing: exit 0" 0 "$RC"

echo "== gate through the settings command string (SA-28)"
mkdir -p "$SCR/home/.claude/hooks"
cp "$GATE" "$LOGHOOK" "$SCR/home/.claude/hooks/"
reset; ns
cmd="$(jq -r '.hooks.PreToolUse[]|select(.matcher=="AskUserQuestion")|.hooks[0].command' "$SETTINGS")"
cmd="${cmd//$PH/$SCR/home}"
printf '%s' "$(pl "$S" Layout 'Which color?')" | env ASK_GATE_STATE="$ST" ASK_GATE_LOG="$LG" ASK_GATE_NOW="$NOW" PATH="${TB%/*}:$PATH" bash -c "$cmd" >/dev/null 2>&1
check "settings PreToolUse command denies a trivial question" 2 "$?"
pcmd="$(jq -r '.hooks.PostToolUse[]|select(.matcher=="AskUserQuestion")|.hooks[0].command' "$SETTINGS")"
pcmd="${pcmd//$PH/$SCR/home}"
AL="$SCR/cmd-answers.jsonl"
rm -f "$AL"
jq -nc --slurpfile f "$FIX/ask-result.json" '{session_id: "s1", cwd: "/work/demo", tool_name: "AskUserQuestion", tool_response: $f[0]}' \
  | env PATH="${TB%/*}:$PATH" OWNER_ANSWERS_LOG="$AL" bash -c "$pcmd" >/dev/null 2>&1
check "settings PostToolUse command logs the fixture" "0/2" "$?/$(wc -l < "$AL" | tr -d ' ')"

echo "== owner-answers log (SA-9, SA-10, SA-11, SA-48)"
AL="$SCR/answers.jsonl"
rm -f "$AL"
post="$(jq -nc --slurpfile f "$FIX/ask-result.json" '{session_id: "s1", cwd: "/work/demo", tool_name: "AskUserQuestion", tool_response: $f[0]}')"
printf '%s' "$post" | OWNER_ANSWERS_LOG="$AL" "$TB" "$LOGHOOK"; check "SA-9 exit 0" 0 "$?"
check "SA-9 one line per answered question" 2 "$(wc -l < "$AL" | tr -d ' ')"
jq -e . "$AL" >/dev/null && ok "SA-9 every line parses" || bad "SA-9 every line parses"
jq -e 'keys == ["answer","cwd","header","notes","question","session","ts"]' "$AL" >/dev/null && ok "SA-10 exact field set" || bad "SA-10 exact field set"
jq -e '.ts|test("^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$")' "$AL" >/dev/null && ok "SA-10 ts format" || bad "SA-10 ts format"
check "SA-10 session and cwd" "s1 /work/demo" "$(head -n 1 "$AL" | jq -r '"\(.session) \(.cwd)"')"
check "SA-10 first line: header, answer, notes" "Color|Blue (Recommended)|Keep it blue for now." "$(head -n 1 "$AL" | jq -r '"\(.header)|\(.answer)|\(.notes)"')"
check "SA-10 multiSelect answer stays one string" "Sections|Intro, Details|" "$(tail -n 1 "$AL" | jq -r '"\(.header)|\(.answer)|\(.notes)"')"
perm="$(stat -f %Lp "$AL" 2>/dev/null || stat -c %a "$AL")"
check "SA-48 mode 600" 600 "$perm"
# FIX-6: 600 from creation. A no-op chmod on PATH and a wide umask would expose a log created at 644.
mkdir -p "$SCR/nochmod"
printf '#!/bin/sh\nexit 0\n' > "$SCR/nochmod/chmod"
chmod +x "$SCR/nochmod/chmod"
rm -rf "$SCR/fresh"
( umask 000; printf '%s' "$post" | env PATH="$SCR/nochmod:$PATH" OWNER_ANSWERS_LOG="$SCR/fresh/logs/a.jsonl" "$TB" "$LOGHOOK" )
perm="$(stat -f %Lp "$SCR/fresh/logs/a.jsonl" 2>/dev/null || stat -c %a "$SCR/fresh/logs/a.jsonl")"
check "FIX-6 answers log is 600 without the chmod, umask 000" 600 "$perm"
rm -rf "$SCR/fresh"
( umask 000; printf '%s' "$(pl s9 Layout 'Which color?')" | env ASK_GATE_STATE="$SCR/fresh/st" ASK_GATE_LOG="$SCR/fresh/gl" ASK_GATE_NOW="$NOW" "$TB" "$GATE" >/dev/null 2>&1 )
perm="$(stat -f %Lp "$SCR/fresh/st" "$SCR/fresh/gl" 2>/dev/null | tr '\n' ' ' || stat -c %a "$SCR/fresh/st" "$SCR/fresh/gl")"
check "FIX-6 gate state and log are 600, umask 000" "600 600 " "$perm"
printf '%s' "$post" | jq -c '.tool_response.questions[0].question = "changed"' | OWNER_ANSWERS_LOG="$SCR/answers-nohdr.jsonl" "$TB" "$LOGHOOK"
check "SA-10 unmatched question has header empty" "" "$(head -n 1 "$SCR/answers-nohdr.jsonl" | jq -r '.header')"
rm -f "$SCR/answers-one.jsonl"
printf '%s' "$post" | jq -c 'del(.tool_response.answers[.tool_response.questions[1].question])' | OWNER_ANSWERS_LOG="$SCR/answers-one.jsonl" "$TB" "$LOGHOOK"
check "SA-9 one key adds one line" 1 "$(wc -l < "$SCR/answers-one.jsonl" | tr -d ' ')"
rm -f "$SCR/answers-none.jsonl"
printf '%s' '{"session_id":"s1","tool_response":{"questions":[]}}' | OWNER_ANSWERS_LOG="$SCR/answers-none.jsonl" "$TB" "$LOGHOOK"
check "SA-9 no answers: exit 0, no line" "0/no" "$?/$([ -e "$SCR/answers-none.jsonl" ] && echo yes || echo no)"
for bad_in in 'not json' ''; do
  rm -f "$SCR/answers-bad.jsonl"
  printf '%s' "$bad_in" | OWNER_ANSWERS_LOG="$SCR/answers-bad.jsonl" "$TB" "$LOGHOOK"
  check "SA-11 input [$bad_in]: exit 0, no line" "0/no" "$?/$([ -e "$SCR/answers-bad.jsonl" ] && echo yes || echo no)"
done
printf '%s' "$post" | OWNER_ANSWERS_LOG="$SCR/regular/x.jsonl" "$TB" "$LOGHOOK"; check "SA-11 unwritable log: exit 0" 0 "$?"
printf '%s' "$post" | env PATH=/nonexistent OWNER_ANSWERS_LOG="$SCR/answers-nojq.jsonl" "$TB" "$LOGHOOK"; check "SA-11 no jq: exit 0" 0 "$?"

echo "== ask-stats (SA-25, SA-26)"
SN=2000000
cutsec=$((SN - 7 * 86400))
iso_of() { date -u -r "$1" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d "@$1" +%Y-%m-%dT%H:%M:%SZ; }
inw="$(iso_of $((SN - 100)))"
old="$(iso_of $((cutsec - 1)))"
SG="$SCR/stats-gate.log"
SA="$SCR/stats-answers.jsonl"
{
  for d in allow-hard allow-hard allow-owner-gate allow-checked deny-first deny-first deny-first allow-second; do
    printf '%s\ts\t%s\tH\tk\n' "$inw" "$d"
  done
  printf '%s\ts\tdeny-first\tH\tk\n' "$old"
} > "$SG"
{
  printf '{"ts":"%s","session":"s","cwd":"c","header":"Layout","question":"q1","answer":"Blue (Recommended)","notes":""}\n' "$inw"
  printf '{"ts":"%s","session":"s","cwd":"c","header":"Layout","question":"q2","answer":"Green (Recommended)","notes":""}\n' "$inw"
  printf '{"ts":"%s","session":"s","cwd":"c","header":"Scope","question":"q3","answer":"Plain label","notes":""}\n' "$inw"
  printf '{"ts":"%s","session":"s","cwd":"c","header":"Scope","question":"q4","answer":"my own words","notes":""}\n' "$inw"
  printf '{"ts":"%s","session":"s","cwd":"c","header":"Scope","question":"q5","answer":"Old (Recommended)","notes":""}\n' "$old"
} > "$SA"
sout="$(ASK_GATE_LOG="$SG" OWNER_ANSWERS_LOG="$SA" ASK_STATS_NOW="$SN" "$TB" "$STATS")"
for want in 'asks 8' 'denied-once 3' 're-asked 1' 'hard-gate 2' 'owner-gate 1' 'checked 1' 'recommended 50%' 'Layout 2 100%' 'Scope 2 0%'; do
  printf '%s\n' "$sout" | grep -qx "$want" && ok "stats: $want" || bad "stats: $want" "$sout"
done
{
  printf '%s\ts\tallow-hard\tH\tk\n' "$(iso_of $((cutsec + 1)))"
  printf '%s\ts\tallow-hard\tH\tk\n' "$(iso_of $((cutsec - 1)))"
} > "$SCR/stats-edge.log"
check "stats: window edge (one second in counted, one out not)" "asks 1" "$(ASK_GATE_LOG="$SCR/stats-edge.log" OWNER_ANSWERS_LOG="$SCR/none.jsonl" ASK_STATS_NOW="$SN" "$TB" "$STATS" | head -n 1)"
snap="$(cksum < "$SG")"
check "SA-26 missing log: no data, exit 0" "no data/0" "$(ASK_GATE_LOG="$SCR/does-not-exist.log" "$TB" "$STATS")/$?"
check "SA-26 read-only" "$snap" "$(cksum < "$SG")"

echo "== meta: a wrong expectation makes the script fail (SA-19)"
( FAILS=0; PASS=0; reset; ns; gcase "deliberately wrong" 0 allow-hard "$(pl "$S" Layout 'Which color?')" >/dev/null; finish >/dev/null )
[ $? -ne 0 ] && ok "a failing case gives a non-zero exit" || bad "a failing case gives a non-zero exit"

echo "== replay of the deck-session questions (SA-46, information only)"
if [ -f "$REPLAY" ]; then
  RST="$SCR/replay-state.txt"; RLG="$SCR/replay.log"
  : > "$RST"; : > "$RLG"
  rn=0
  while IFS= read -r line; do
    [ -n "$line" ] || continue
    rn=$((rn + 1))
    h="$(printf '%s' "$line" | jq -r '.header')"
    q="$(printf '%s' "$line" | jq -r '.question')"
    jq -nc --arg s "replay$rn" --arg h "$h" --arg q "$q" \
      '{session_id: $s, tool_name: "AskUserQuestion", tool_input: {questions: [{header: $h, question: $q, options: [], multiSelect: false}]}}' \
      | env ASK_GATE_STATE="$RST" ASK_GATE_LOG="$RLG" ASK_GATE_NOW="$NOW" "$TB" "$GATE" >/dev/null 2>&1
  done < "$REPLAY"
  echo "replay: allow-hard $(cut -f3 "$RLG" | grep -c '^allow-hard$'), deny-first $(cut -f3 "$RLG" | grep -c '^deny-first$')"
else
  echo "replay: skipped (no file at $REPLAY)"
fi

finish
