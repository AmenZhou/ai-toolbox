#!/usr/bin/env bash
# test-task-orchestrate.sh — control plane + SKILL.md invariants for /task-orchestrate
#
# Two invocation forms:
#   1. Copied into a project's control plane, run from that project's root:
#        bash .orchestrate/tests/test-task-orchestrate.sh
#      (PROJECT_ROOT defaults to two directories up from this script's location)
#   2. Run directly from its ai-toolbox source location (no copy needed) by pointing
#      PROJECT_ROOT at the target project explicitly — e.g. this project no longer has
#      an .orchestrate/tests/ copy destination (archived 2026-08-06, by design):
#        PROJECT_ROOT=$HOME/apps/ai-console \
#          bash skills/task-orchestrate/tests/test-task-orchestrate.sh
set -euo pipefail

PASS=0
FAIL=0
PROJECT_ROOT="${PROJECT_ROOT:-$(cd "$(dirname "$0")/../.." && pwd)}"
# A run from a git worktree must set SKILL_SRC to that worktree's SKILL.md; the default is the main checkout.
SKILL_SRC_DEFAULT="$HOME/apps/ai-toolbox/skills/task-orchestrate/SKILL.md"
SKILL_SRC="${SKILL_SRC:-$SKILL_SRC_DEFAULT}"
SKILL_INSTALLED="$HOME/.claude/skills/task-orchestrate/SKILL.md"
MONITOR_DIR="$HOME/apps/ai-toolbox/skills/task-orchestrate/monitor"
CURSOR_AGENT="$HOME/.local/bin/cursor-agent"

ok()   { echo "  ✓ $1"; PASS=$((PASS+1)); }
fail() { echo "  ✗ $1"; FAIL=$((FAIL+1)); }

skill_has() {
  local pattern="$1"
  local label="$2"
  if grep -qE "$pattern" "$SKILL_SRC" 2>/dev/null; then
    ok "$label"
  else
    fail "$label"
  fi
}

skill_lacks() {
  local pattern="$1"
  local label="$2"
  if grep -qE "$pattern" "$SKILL_SRC" 2>/dev/null; then
    fail "$label"
  else
    ok "$label"
  fi
}

echo ""
echo "── task-orchestrate — test suite ────────────────"

# ── 1. Control plane layout ───────────────────────────────────────────────────
echo ""
echo "1. Control plane layout"

for dir in inbox inbox/gated inbox/processed logs tasks; do
  if [ -d "$PROJECT_ROOT/.orchestrate/$dir" ]; then
    ok ".orchestrate/$dir/ exists"
  else
    fail ".orchestrate/$dir/ missing"
  fi
done

if [ -f "$PROJECT_ROOT/.orchestrate/project.md" ]; then
  ok "project.md exists"
else
  fail "project.md missing"
fi

if grep -q "## Shared Context" "$PROJECT_ROOT/.orchestrate/project.md" 2>/dev/null; then
  ok "project.md has Shared Context section"
else
  fail "project.md missing Shared Context section"
fi

if grep -q "## Task Registry" "$PROJECT_ROOT/.orchestrate/project.md" 2>/dev/null; then
  ok "project.md has Task Registry section"
else
  fail "project.md missing Task Registry section"
fi

# ── 2. SKILL.md invocation modes ─────────────────────────────────────────────
echo ""
echo "2. SKILL.md invocation modes"

if [ -f "$SKILL_SRC" ]; then
  ok "SKILL.md source exists in ai-toolbox"
else
  fail "SKILL.md source missing at $SKILL_SRC"
fi

skill_has '\| `resume`' "invocation table includes resume"
skill_has 'Any other non-empty string' "invocation table documents new-task mode"
skill_has 'needs_human' "registry status values documented (needs_human)"

# ── 4. Execution + logging invariants ─────────────────────────────────────────
echo ""
echo "4. Execution + logging invariants"

skill_has 'acceptance_criteria_met' "PHASE OUTPUT includes acceptance_criteria_met"
skill_has 'test_evidence' "PHASE OUTPUT includes test_evidence field"
skill_has 'Phase N \(retry' "phase logs label retries distinctly"
skill_has '\{ID\}-phase\{N\}\.log' "phase log path pattern documented"
skill_has '\{ID\}-verify\.log' "verify log path pattern documented"
skill_has 'make test' "verify run detects Makefile test target"
skill_has 'orchestrate-history' "completion archives to orchestrate-history"
skill_has 'reasoning phase.*agent/premium' "executor table maps reasoning phases to agent/premium"
skill_has 'Mandatory final phase.*Test & Verify' "plan requires mandatory Test & Verify final phase"
skill_has 'Background Job Dry-Run' "verify phase mandates dry-run for background jobs"
skill_has 'Project-local smoke scripts' "verify phase mandates running inbox-referenced smoke scripts"
skill_has 'disqualifies PASS' "critic gate: any ✗ in AC → PARTIAL minimum"
skill_has 'fork-hook verification gate' "critic gate: fork-hook verification non-skippable"
skill_has 'ForkHookVerifier' "fork-spawning phases must verify via ForkHookVerifier, not self-report"
skill_has 'Premium: retry 1.*premium; retry 2.*Rabbit Hole Prevention' "premium retry cap documented (retry 2 → halt)"
skill_has 'confidence-only gate' "critic applies confidence gate for simple/instructional phases"
skill_has '6c\. Auto-enqueue wiki-sync' "Completion §6c documents wiki-sync auto-enqueue sub-step"
skill_has 'enqueue-wiki-sync\.sh <ID>' "§6c documents the model-path mirror call to enqueue-wiki-sync.sh"
skill_has 'supplements.*does not replace or modify.*orchestrate-daily-wiki-ingest' "§6c states it supplements (not replaces) orchestrate-daily-wiki-ingest"
skill_has 'kind: wiki-sync' "§6c documents the kind: wiki-sync ticket contract"

# ── §6c/§6d reconciliation with manual-only reality (task 20260809-021452) ────
skill_has 'Non-functional without the async infra' \
  "§6c states plainly it's non-functional without enqueue-wiki-sync.sh + async tend"
skill_has '2026-08-06' \
  "§6c cites this project's 2026-08-06 archival as the concrete example"
skill_has 'mandatory, self-contained, never silent' \
  "§6d heading states it's the mandatory, self-contained, never-silent step"
skill_has 'independent of §6c' \
  "§6d states it does not depend on §6c's ticket-file succeeding"
skill_has 'decide if this is worth persisting' \
  "§6d Step 1 is the persistence-worthiness gate"
skill_has 'grounded-investigate/SKILL\.md`.s own Step 6' \
  "§6d Step 1 cites grounded-investigate's Step 6 as the reused judgment, not a reinvented one"
skill_has 'Never skip silently either way' \
  "§6d states the worthiness decision itself is never silent"
skill_has 'Existing closely-related page, still `lifecycle: active`' \
  "§6d Step 2 precedence tier 1: append to an existing active page"
skill_has 'Use the `wiki-capture` skill' \
  "§6d Step 2 precedence tier 2: wiki-capture for a substantial new finding"
skill_has 'topic-page-append mechanism' \
  "§6d Step 2 precedence tier 3: topic-page fallback for routine outcomes"
skill_has 'mandatory `log\.md` line' \
  "§6d Step 3 requires a log.md CAPTURE line regardless of which path was used"
skill_has 'Wiki: persisted to <page path>' \
  "§6d Step 4 requires the never-silent Wiki: output line"

# ── §6b/§6b-direct reconciliation with manual-only reality (task 20260809-024845) ─
skill_has '6b \(removed 2026-08-09\)' \
  "§6b marks the async auto-enqueue mechanism as removed, not implemented"
skill_has 'async infrastructure that used to defer review to a later tend cycle' \
  "§6b explains why the async infrastructure was removed and what it used to do"
skill_has '.orchestrate/bin/.*directory is confirmed.*entirely empty and intentionally so' \
  "§6b cites .orchestrate/bin/ being entirely empty as concrete evidence of intentional removal"
skill_has '6b-direct\. Direct independent review' \
  "§6b-direct heading exists as the mandatory synchronous mechanism"
skill_has 'This step exists because the async infrastructure.*is gone and will not return' \
  "§6b-direct explains why this step exists (async infra is gone)"
skill_has 'runs an independent review.*synchronously, in the current session' \
  "§6b-direct states the review runs synchronously in the current session, not deferred"
skill_has 'The "tests" half of.*original job is already covered by Completion step 4' \
  "§6b-direct explicitly defers the tests half to Completion step 4 rather than duplicating it"
skill_has 'no shared context from the implementation phases' \
  "§6b-direct dispatches a fresh, independent Agent() call for genuine review independence"
skill_has 'Review: <PASS \| PARTIAL: <gap> \| FAIL: <reason>>' \
  "§6b-direct requires the never-silent Review: output line"

# ── 4b. Learning plan (task 20261226-015654): R1-R9 rules + R9 guards ─────────
echo ""
echo "4b. Learning ledger, replan, manifest, park (R1-R9) and guards"

# R1 — learning ledger
skill_has '^## Learning Ledger & Replan' "R1 ledger: section 'Learning Ledger & Replan' exists"
skill_has '\{ID\}-learned\.md' "R1 ledger: one append-only file per task at logs/{ID}-learned.md"
skill_has 'L<n> \| phase <k> \| fact\|decision\|constraint\|failure' "R1 ledger: entry line format with the four entry types"
skill_has 'evidence: <path:line or command output file> \| affects: <phase numbers> \| scope: task\|project' "R1 ledger: entry carries evidence, affects and scope fields"
skill_has "agent's self-report alone is not evidence" "R1 ledger: an agent self-report alone is not evidence"
skill_has 'plus every `scope: project` entry' "R1 ledger: phase start reads affecting entries plus project-scope entries"
skill_has 'never paste ledger text into the prompt' "R1 ledger: agent prompts get the ledger PATH, never pasted text"
skill_has 'recorded as `decision` entries' "R1 ledger: an owner answer is recorded as a decision entry"
skill_has 'is not asked again in the task' "R1 ledger: a question the ledger or owner-answers log answers is not re-asked"

# R2 — replan checkpoint
skill_has '\*\*Replan checkpoint\*\*' "R2 replan: checkpoint step exists in Step C"
skill_has '\*\*ENVELOPE\*\*: the Goal, the Rules and Out of Scope, the approved `## Manifest`, and the final phase' "R2 replan: envelope = Goal, Rules/Out of Scope, manifest, final-phase ACs"
skill_has 'one line under `## Plan changes`' "R2 replan: each change is one line under ## Plan changes"
skill_has 'Never lower or remove an acceptance criterion' "R2 replan: never lower or remove an acceptance criterion"
skill_has 'At most 3 replans per task' "R2 replan: cap of 3 replans, the 4th is an owner gate"
skill_has 'touches 3 or more phases gets a read-only `plan-verifier` pass' "R2 replan: plan-verifier pass when 3+ phases change"
skill_has 'At most 2 fix phases per task' "R2 replan: fix-phase cap of 2 after a failed verification"

# R3 — manifest
skill_has '`## Manifest` \(mandatory section of the plan\)' "R3 manifest: plan has a mandatory ## Manifest section"
skill_has 'approves the plan AND the manifest' "R3 manifest: one go approves the plan AND the manifest"
skill_has 'An action inside the manifest never pauses' "R3 manifest: an action inside the manifest never pauses"
skill_has 'one outside it is an `\[owner-gate\]`' "R3 manifest: an action outside the manifest is an owner-gate"
skill_has 'it approves the plan AND its `## Manifest`' "R3 manifest: On go section says go approves plan and manifest"

# R4 — questions
skill_has 'decided: X \(source: Y\)' "R4 questions: non-critical questions become decided: X (source: Y)"
skill_has 'Only a \*\*critical\*\* question' "R4 questions: only critical questions are asked, before the go"
skill_has 'After the go no routine question is asked' "R4 questions: no routine question after the go"
skill_has '`ask-one-by-one`' "R4 questions: critical questions asked one at a time via ask-one-by-one"

# R5 — gate tier
skill_has 'behaves as `light`' "R5 gate tier: moderate behaves as light in gated mode"
skill_has 'heavy \(Priority-1 action\), action NOT in the `## Manifest`' "R5 gate tier: a Priority-1 action outside the manifest parks the phase"
skill_has 'heavy \(Priority-1 action\), action in the `## Manifest`' "R5 gate tier: heavy inside the manifest does not pause"
skill_lacks 'moderate. AND mode .gated. → pause' "R5 gate tier: Step C no longer pauses moderate in gated mode"
skill_lacks '⏸ Ready for Phase N\+1' "R5 gate tier: the per-phase moderate pause prompt is gone"

# R6 — blocked phase
skill_has '\*\*Park, don.t halt\.\*\*' "R6 park: a genuine block is parked, not halted"
skill_has '`parked_at: <ISO>`, `needs:`, `why:` and `to_clear:`' "R6 park: parked_at / needs / why / to_clear in the phase block"
skill_has 'keeps running, in both modes' "R6 park: independent phases keep running in both modes"
skill_has 'the owner is asked ONCE in the end review' "R6 park: owner is asked once, in the end review (R12 moved it from mid-run)"
skill_has '^\*\*1\. Check for trivial self-resolution first' "R6 park: Auto-Resolution Check stays as written"
skill_has '^\*\*2\. If none of those resolve it, apply the Human-Only Block Classifier' "R6 park: Human-Only Block Classifier stays as written"
skill_has 'The retry ladder is unchanged' "R6 park: retry ladder unchanged"
skill_lacks 'halt and gate the human' "R6 park: Auto Mode Loop no longer halts on a block"

# R7 — resume and session budget
skill_has 'Session Budget yield stays' "R7 resume: Session Budget yield stays and its limit is stated"
skill_has 'the tail of the Learning Ledger' "R7 resume: resume reads the ledger tail"
skill_has 'Read the tail of `\.orchestrate/logs/\{ID\}-learned\.md`' "R7 resume: State File & Resume reads the ledger tail"

# R8 — completion
skill_has 'promote every `scope: project` entry' "R8 completion: project-scope ledger entries are promoted"
skill_has 'ONE digest at the end' "R8 completion: one digest at the end"
skill_has 'Digest: decided <n>.*plan changes <n>.*parked <n>.*promoted learnings <n>' "R8 completion: digest carries decided / plan changes / parked / promoted learnings"
skill_has '[Aa]pply the fix-phase rule from \*\*Learning Ledger & Replan\*\*' "R8 completion: the fix-phase rule replaces the gaps gate"
skill_has 'Completion itself stays mandatory' "R8 completion: Completion stays mandatory"

# R9 — guards that must survive the rewrite
skill_has 'An explicit "go" or "go auto" is still required before any execution' "R9 guard: explicit go before any execution"
skill_has '^## Permission Check' "R9 guard: Permission Check section present"
skill_has '`git push` \(any form\)' "R9 guard: Priority-1 list keeps git push"
skill_has 'kubectl scale\|patch\|rollout\|apply` without `--dry-run`' "R9 guard: Priority-1 list keeps mutating kubectl"
skill_has 'bare `rm` \(any invocation' "R9 guard: Priority-1 list keeps bare rm"
skill_has 'bare `mv` \(any invocation' "R9 guard: Priority-1 list keeps bare mv"
skill_has 'a file write outside the project root' "R9 guard: Priority-1 list keeps write outside project root"
skill_has 'delete or overwrite, push/publish/share, money, privacy, a template `\[human\]` step, a decision the owner said they want to make' "R9 guard: owner-gate categories listed"
skill_has 'always gate when not in the manifest' "R9 guard: owner-gate categories always gate outside the manifest"
skill_has 'Fork-hook verification \(inline or Agent-dispatched phases alike, non-skippable' "R9 guard: fork-hook verification section present"
skill_has 'independent-verifier gate — high-stakes execution phases' "R9 guard: independent-verifier gate present"
skill_has 'all four checkboxes are checked' "R9 guard: Completion four-checkbox rule present"
skill_has 'Improvement Suggestions filed \(or "none: reason"\)' "R9 guard: Completion item 4 (Improvement Suggestions) present"
skill_has 'Shared Context updated \(or "n/a' "R9 guard: Completion item 3 (Shared Context) present"

# Review round 1 fixes (task 20261226-015654)
GUIDE_SRC="$(dirname "$SKILL_SRC")/GUIDE.md"
guide_lacks() {
  if grep -qE "$1" "$GUIDE_SRC" 2>/dev/null; then fail "$2"; else ok "$2"; fi
}
# 1 park-only wording
skill_has 'park the phase, reviewed once at the end \(never self-approved\)' "R1fix park-only: table row says park, reviewed once at the end"
skill_lacks 'pause in \*\*both\*\* modes' "R1fix park-only: old 'pause in both modes' gone"
skill_lacks 'pauses even in auto mode' "R1fix park-only: old 'pauses even in auto mode' gone"
skill_lacks 'feeds-approval-gate\) and not in the manifest' "R1fix park-only: old heavy-or-feeds-approval prompt gone"
skill_has '`approve` means the owner adds the action to the manifest' "R1fix park-only: approve = owner adds the action to the manifest"
guide_lacks 'Proceeding requires approval' "R1fix park-only: GUIDE has no second pause prompt"
guide_lacks 'Retries automatically, then pauses' "R1fix GUIDE: old retry-then-pause row gone"
guide_lacks 'Tend watchdog \|' "R1fix GUIDE: removed Tend watchdog row gone"
guide_lacks 'would be the 4th replan' "R1fix GUIDE: no 4th-replan wording"
# 2 pre-run manifest check
skill_has '\*\*Pre-run manifest check' "R2fix pre-run: check exists in the Execution Loop"
skill_has 'PARK the phase without running it' "R2fix pre-run: out-of-manifest phase parked without running"
skill_has 'needs: owner approval of <action>' "R2fix pre-run: park carries needs: owner approval of <action>"
skill_has 'Step C only records `✓` here' "R2fix pre-run: Step C only records the check result"
skill_has 'stays under the project CLAUDE.md review-script rule even when the manifest lists it' "R2fix pre-run: live kubectl/helm stays under the review-script rule"
skill_has 'applies to failures, not to a park caused by a missing manifest approval' "R2fix pre-run: Auto-Resolution Check does not unpark a missing approval"
skill_has 'treated as an empty manifest' "R2fix pre-run: a plan with no ## Manifest is an empty manifest"
# 3 matrix-heavy
skill_has 'behaves as `moderate` \(audit note, no pause\)' "R3fix matrix-heavy: no Priority-1 action behaves as moderate"
skill_lacks 'Every `heavy` action must also appear' "R3fix matrix-heavy: old 'every heavy action in Manifest' wording gone"
# 13 replan envelope
skill_has 'Never drop Test & Verify or Completion' "R13fix replan: never drop Test & Verify or Completion"
skill_has "dropped phase's acceptance criteria must move to a remaining phase" "R13fix replan: dropped phase's ACs move on"
skill_has 'means the Test & Verify phase' "R13fix replan: final phase = Test & Verify"
# 14 fix-phase
skill_has 'only after the retry ladder is exhausted' "R14fix fix-phase: starts after the retry ladder"
skill_has 'Insert it immediately BEFORE Test & Verify in both cases' "R14fix fix-phase: inserted before Test & Verify in both cases"
skill_has 'reset the failed verify phase to `pending` and run it again' "R14fix fix-phase: failed verify phase reset and re-run"
skill_has 'renumbers the later phases and their `depends_on` in the task file only' "R14fix fix-phase: renumbering rule (task file only)"
skill_has 'outside the 3-replan count' "R14fix fix-phase: logged, outside the replan count"
skill_has 'Completion stays last and its checkboxes stay unchecked' "R14fix fix-phase: Completion stays last with unchecked boxes"
# 5 counters and plan-verifier
skill_has 'replans: 0`, `fix_phases: 0` and `manifest_approved' "R5fix counters: replans, fix_phases, manifest_approved initialised"
skill_has 'Each replan beyond the 3rd is an owner gate' "R5fix replan: every replan beyond the 3rd is an owner gate"
skill_has 'A REVISE result means revise the replan once' "R5fix replan: REVISE rule"
skill_has 'a second REVISE is an owner gate' "R5fix replan: second REVISE is an owner gate"
# 6 no halt
skill_lacks 'retry 3 → halt' "R6fix: ladder no longer says halt"
skill_lacks 'halt on retry 4' "R6fix: inline ladder no longer says halt"
# 12 claim not proof
skill_has "An agent's report is a claim, not proof" "R12fix critic: an agent report is a claim, not proof"
# 10 go vs go auto
skill_has 'What `go` and `go auto` still differ in' "R10fix: go vs go auto difference stated"
# 19 conditional manifest items
for t in deck feature skill; do
  if grep -q 'A conditional manifest item keeps its condition' "$(dirname "$SKILL_SRC")/../../workflows/templates/$t.md" 2>/dev/null; then
    ok "R19fix template $t: conditional manifest item keeps its condition"
  else
    fail "R19fix template $t: conditional manifest item keeps its condition"
  fi
done

# Review round 2 fixes (task 20261226-015654)
TPL_DIR="$(dirname "$SKILL_SRC")/../../workflows/templates"
WF_SRC="$(dirname "$SKILL_SRC")/../task-workflow/SKILL.md"
README_SRC="$(dirname "$SKILL_SRC")/README.md"
file_has() {
  if grep -qE "$2" "$1" 2>/dev/null; then ok "$3"; else fail "$3"; fi
}
skill_has 'None remain and none parked → Completion' "R2r2 auto loop: Completion only when none remain and none parked"
skill_has 'None ready but some parked → step 7' "R2r2 auto loop: none ready but some parked goes to the ask-once step"
skill_has 'The ledger is append-only and is not edited' "R2r2 renumber: the ledger is not edited"
skill_has 'ONE `decision` ledger line that maps old to new phase numbers' "R2r2 renumber: one decision line maps old to new numbers"
skill_has 'add it to Test & Verify.s `depends_on`' "R2r2 fix-phase: added to Test & Verify depends_on"
skill_has '`total_phases` is \+1 per insert and -1 per drop' "R2r2 replan: total_phases +1 per insert, -1 per drop"
skill_has 'Test & Verify stays the last phase before Completion' "R2r2 fix-phase: Test & Verify stays last before Completion"
skill_has 'continue without a new go: the go was already given' "R2r2 resume: manifest_approved resumes without a new go"
skill_has 'costs one resume, never a question' "R2r2 resume: Session Budget yield costs one resume"
file_has "$GUIDE_SRC" 'continues without a new go' "R2r2 resume: GUIDE says the same"
skill_has '\*\*Overwrite\*\* means replacing or deleting an existing file that is not a declared output of the phase and was not created by this task' "R2r2 overwrite is defined"
skill_has 'the \*\*project root\*\* is the directory whose `.orchestrate/` holds the task file' "R2r2 project root is defined"
skill_has 'covered by the go and is not parked; any other outside write needs a manifest line' "R2r2 declared-output writes are covered by the go"
skill_has 'abort · instruct · approve' "R2r2 park prompt offers approve"
skill_has 'AND no `parked_at:`' "R2r2 ready rule excludes parked phases"
skill_has '\*\*Owner gate \(meaning\)\.\*\*' "R2r2 owner gate meaning is stated once"
skill_has 'is parked with `needs: owner decision on <x>`; independent phases run, dependents wait' "R2r2 owner gate meaning: a stuck phase is parked, independent phases run (no mid-run ask)"
skill_has 'owner gate \(see \*\*Owner gate\*\* in Learning Ledger' "R2r2 Rabbit Hole refers to the owner gate meaning"
skill_has 'The manifest path \(the approved `## Manifest`' "R2r2 agent prompt carries the manifest path"
skill_has 'an action outside it goes in `blockers`, not executed' "R2r2 agent prompt: outside action goes in blockers"
skill_has '`phase 0` entries are allowed when the ledger is created at the go' "R2r2 ledger: phase 0 entries allowed at the go"
skill_has 'A non-critical question after the go is decided by you and recorded as a `decision` entry' "R2r2 ledger: post-go non-critical question is a decision entry"
skill_has 'owner-answers\.jsonl:<line>' "R2r2 ledger: owner answer evidence pointer named"
skill_has 'A failed verification counts as exhausted at once' "R2r2 fix-phase: a failed verification counts as retry-exhausted at once"
skill_has 'Low confidence alone \(no ✗\) goes to the Goal Self-Assessment, not a fix phase' "R2r2 job verification: low confidence alone is not a fix phase"
skill_has 'every other Priority-1 action by exact command or path' "R2r2 manifest lists every Priority-1 action by command or path"
skill_has 'Ask the spec question once at plan time \(recommended default: update the spec first\)' "R2r2 manifest: spec question asked once at plan time"
skill_has '`heavy` marks a Priority-1 match' "R2r2 gate tier: heavy marks a Priority-1 match"
skill_has 'Priority 2 only adds the moderate audit note' "R2r2 gate tier: Priority 2 only adds the audit note"
OOM='outside the manifest the phase is parked and the owner is asked once, when nothing else can run'
for f in "$GUIDE_SRC" "$README_SRC" "$WF_SRC" "$TPL_DIR/deck.md" "$TPL_DIR/feature.md" "$TPL_DIR/skill.md"; do
  file_has "$f" "$OOM" "R2r2 out-of-manifest sentence in $(basename "$(dirname "$f")")/$(basename "$f")"
done
file_has "$TPL_DIR/feature.md" 'unless the action is in the manifest' "R2r2 feature: ask-before-overwrite has the manifest exception"
file_has "$TPL_DIR/feature.md" '^manifest: create the worktree' "R2r2 feature: worktree step has a manifest line"
file_has "$TPL_DIR/skill.md" 'unless the action is in the manifest; after a yes' "R2r2 skill: ask-before-overwrite has the manifest exception"
file_has "$TPL_DIR/skill.md" 'manifest: .*mv @@HOME@@/.claude/skills/' "R2r2 skill: install manifest lists the mv to the backup path"
file_has "$WF_SRC" 'Optional: gated actions this step may take|manifest: <optional' "R2r2 R11 task-workflow has the manifest: step field"
file_has "$WF_SRC" '`## Manifest`, after `## Out of Scope`' "R2r2 R11 task-workflow maps step manifests to ## Manifest"
for t in deck feature skill; do
  file_has "$TPL_DIR/$t.md" 'Optional step field `manifest:`' "R2r2 R11 template $t has the manifest: field"
  file_has "$TPL_DIR/$t.md" "the plan's \`## Manifest\` collects them" "R2r2 R11 template $t maps manifest lines to ## Manifest"
done
file_has "$TPL_DIR/deck.md" '^version: 7$' "R2r2 R11 deck template is version 7"
file_has "$TPL_DIR/feature.md" '^version: 5$' "R2r2 R11 feature template is version 5"
file_has "$TPL_DIR/skill.md" '^version: 4$' "R2r2 R11 skill template is version 4"
skill_has '\*\*Write\*\* at Step C, for ✅ and ⚠️ alike' "R2r2 ledger: written at Step C for pass and partial alike"

# Review round 3 fixes (task 20261226-015654)
skill_lacks 'OR any ❌ blocked' "R3r3 no old 'OR any ❌ blocked' wording"
skill_lacks 'halt there' "R3r3 no old 'halt there' wording"
skill_lacks 'Heavy-tier exception' "R3r3 no old 'Heavy-tier exception' wording"
skill_has 'a ❌ that is not a classifier-confirmed external block follows the ⚠️ retry ladder and then Rabbit Hole Prevention; only a classifier-confirmed block is parked' "R3r3 Step C: non-classifier ❌ follows the retry ladder; only a confirmed block is parked"
skill_has '7\. ❌ → .*not a classifier-confirmed external block follows the ⚠️ retry ladder' "R3r3 Auto loop step 7 matches the Step C ❌ branch"
skill_has 'a classifier-confirmed ❌ block parks that phase, any other ❌ follows the ⚠️ retry ladder' "R3r3 Gated loop matches the Step C ❌ branch"
skill_has 'renumbering never renames a log' "R3r3 renumber: phase log write says logs are never renamed"
skill_has 'Renumbering never renames a phase log: each phase keeps its `result_log:` pointer' "R3r3 renumber: each phase keeps its result_log pointer"
skill_has '\{ID\}-phase\{N\}-fix\{n\}\.log' "R3r3 fix phase uses a fresh log name"
skill_has '\{ID\}-phase\{N\}-new\{n\}\.log' "R3r3 inserted phase uses a fresh log name"
skill_has 'the old-to-new map goes in that same line' "R3r3 renumber: map is in the same decision line"
skill_has 'log its `result_log:` names, not the phase number' "R3r3 Completion usage roll-up reads result_log"
skill_has 'is not a park: it follows the fix-phase rule' "R3r3 a failed verification is not a park"
skill_has '^\*\*Ledger read \(every phase start\):\*\*' "R3r3 Execution Loop has the Ledger read step"
skill_has 're-check each `parked` phase.s `to_clear:`' "R3r3 resume re-checks parked to_clear"
skill_has 'whose `to_clear:` is now true is cleared and retried' "R3r3 Step C: resume clears and retries a parked phase"
skill_has 'that already ran .*with no `manifest_approved:` counts the old go and an empty manifest' "R3r3 resume: only a task that already ran counts the old go and an empty manifest"
skill_has 'status is `awaiting_go` or `pending`, or there is no `manifest_approved:` and no phase is past `pending`, re-present the plan and wait for "go"' "R4 resume: an awaiting_go plan is re-presented and waits for go"
skill_has 'a written `mode: auto` is not a go' "R4 resume: a written mode: auto is not a go"
skill_has 'normal phase whose ❌ or ⚠️ ladder is exhausted goes to Rabbit Hole Prevention, not to a fix phase' "R4 fix-phase: an exhausted normal phase goes to Rabbit Hole Prevention"
skill_has '`✗` line in Job Verification that names phase N' "R4 fix-phase: trigger is a Job Verification line naming phase N"
skill_lacks 'a `✗` in a normal phase' "R4 no old 'a ✗ in a normal phase' wording"
skill_has 'a pattern entry covers `rm`/`mv` inside it' "R4 manifest: a path pattern covers task-created scratch files"
skill_has 'has the `task:` line, the manifest and the final phase.s acceptance criteria as its envelope' "R4 envelope for a plan without Goal/Out of Scope"
skill_has 'resume treats a missing one as empty' "R4 resume: missing Plan changes is empty"
skill_has 'a critical question that arises after the go is a blocker' "R4 post-go critical question parks the phase"
skill_has 'park Test & Verify with `needs: owner decision on verification gaps`' "R4 fix-phase cap parks Test & Verify"
skill_lacks 'gate with `⚠ Verification found gaps`' "R4 no separate Verification gaps gate"
file_has "$GUIDE_SRC" '\*\*approve\*\* — add the parked action to the manifest' "R4 GUIDE explains approve"
file_has "$TPL_DIR/feature.md" 'Do not delete, move or overwrite a file unless the action is in the manifest' "R4 feature template: no ask, park outside the manifest"
file_has "$(dirname "$SKILL_SRC")/../task-workflow/SKILL.md" 'it is not accuracy-only: handle it as an ordinary comment' "R4 task-workflow: accuracy-only with no source is an ordinary comment"
skill_has 'A conditional manifest item keeps its condition: it runs only when its condition holds' "R3r3 pre-run check: conditional manifest item keeps its condition"
skill_has 'action in the owner-gate categories of \*\*Gate Tier\*\*' "R3r3 pre-run check points to the Gate Tier categories"
skill_has 'A template `human` step \(a phase marked `owner gate`\) is not manifest-checked: it is parked by its own definition' "R3r3 pre-run check: human phase is not manifest-checked, it is parked"
skill_has 'the classifier.s C6 does not apply to it' "R3r3 agent prompt: out-of-manifest blocker is parked, C6 does not apply"
skill_lacks 'the only routine stop besides the Session Budget yield and MCP gates' "R3r3 old 'only routine stop' wording gone (R12)"
skill_has 'the one routine pause this skill does not eliminate' "R3r3 Session Budget: one routine pause"
skill_has 'the question starting `\[owner-gate\]`' "R3r3 park prompt uses AskUserQuestion with [owner-gate]"
skill_has 'where "adopt" is the `replan` option' "R3r3 Rabbit Hole: the end review offers the revision as the replan option"
skill_has 'heavy` marks a Priority-1 match or the matrix.s heavy cell' "R3r3 gate tier: heavy marks Priority-1 or the matrix heavy cell"
skill_has 'in the plan as approved at the go' "R3r3 declared outputs count only as approved at the go"
skill_has 'Adding or changing a phase.s `outputs:` or declared files is an envelope exit' "R3r3 replan: changing outputs is an envelope exit"
skill_has 'An inserted phase goes immediately before Test & Verify' "R3r3 replan: inserts go before Test & Verify"
skill_has 'the fix phase depends on the phases that criterion needs' "R3r3 fix phase depends on what its criterion needs"
skill_has 'evidence correction at verification, not a replan' "R3r3 reconcile-and-document is not a replan"
skill_has 'unit ID `\{ID\}-replan-\{n\}`' "R3r3 plan-verifier unit ID is defined"
skill_has 'listed under `## Plan changes`' "R3r3 plan-verifier: changed phases are listed under Plan changes"
skill_has 'file:line of the source that answered it' "R3r3 ledger: post-go decision evidence"
skill_has "Completion's own bookkeeping .* is covered by the go and is not manifest-checked" "R3r3 Completion bookkeeping is covered by the go"
skill_has 'For any spec-update step the go is the yes' "R3r3 spec-update step: the go is the yes"
file_has "$WF_SRC" 'For any spec-update step the go is the yes' "R3r3 task-workflow: spec-update step, the go is the yes"
file_has "$TPL_DIR/feature.md" '^manifest: update the specs in \{spec_dir\} \(omit if \{spec_dir\} is none\)' "R3r3 feature: specs step has a manifest line"
file_has "$TPL_DIR/feature.md" 'The go is the yes' "R3r3 feature: specs step says the go is the yes"
file_has "$TPL_DIR/feature.md" 'and every write, commit and test run inside it' "R3r3 feature: worktree manifest line covers writes inside the worktree"
file_has "$TPL_DIR/deck.md" '^manifest: edit existing_deck and its spec \(only if existing_deck is given\)' "R3r3 deck: spec step has an existing_deck manifest line"
file_has "$TPL_DIR/deck.md" 'The spec step has one' "R3r3 deck: rule no longer says the template has no manifest step"
for s in tests agent-review final-review; do
  if awk -v s="### $s " 'index($0,s)==1{f=1;next} /^### /{f=0} f&&/^manifest: edit the skill folder/{found=1} END{exit !found}' "$TPL_DIR/skill.md"; then
    ok "R3r3 skill: step $s has the skill-folder manifest line"
  else
    fail "R3r3 skill: step $s has the skill-folder manifest line"
  fi
done
file_has "$TPL_DIR/skill.md" 'park the phase with `needs: owner approval to overwrite`' "R3r3 skill: install parks instead of stopped"
file_has "$GUIDE_SRC" 'abort · instruct · approve' "R3r3 GUIDE: park prompt lists approve"
file_has "$GUIDE_SRC" 'only when the block is a classifier-confirmed external one' "R3r3 GUIDE: only a confirmed external block parks"
file_has "$README_SRC" '^\| `approve` \|' "R3r3 README: failure table lists approve"

# ── R12 review at the end (owner's request, both modes) ──────────────────────
echo ""
echo "4c. Review at the end (R12): judge conservatively, one review after Completion"
skill_has '^## Review at the End' "R12: section 'Review at the End' exists"
skill_has 'Take the conservative choice yourself: the plan stays as it is' "R12: conservative gates take the conservative choice themselves"
skill_has 'it does NOT ask in the middle of the run' "R12: the former owner gates no longer ask mid-run"
skill_has 'ONE line under `## Review at end` in the task file' "R12: one line per decision under ## Review at end"
skill_has 'decided: X \(source: Y\) \| why: <reason> \| alternative:' "R12: the Review at end line carries decided / why / alternative"
skill_has 'never a Priority-1 or owner-gate-category action' "R12: the conservative choice is never a Priority-1 or owner-gate action"
skill_has 'an MCP phase not covered by `mcp_preauthorized` or a manifest line is PARKED \(`needs: owner approval to use <connector>`\), never self-approved' "R12: an uncovered MCP phase is parked, never self-approved"
skill_lacks 'Mid-flow: pause before each MCP phase' "R12: old MCP mid-flow pause gone"
skill_lacks 'an MCP phase pauses for approval unless pre-authorized' "R12: old gated-mode MCP pause gone"
skill_has 'is parked in either mode and is NEVER self-approved' "R12: out-of-manifest Priority-1 or owner-gate action is never self-approved"
skill_has '\*\*Park, never self-approve\.\*\*' "R12: owner-gate-category actions are parked, never self-approved"
skill_has 'a template `human` step \(a phase marked `owner gate`\); an MCP phase' "R12: a template human step (owner gate phase) is parked the same way"
skill_has 'Independent phases keep running, dependents wait, the run goes on to the end' "R12: independent phases run, dependents wait, run goes on"
skill_has '\*\*The end review\.\*\* When no ready phase remains, Completion runs for the finished work' "R12: end review after Completion for the finished work"
skill_has 'The digest gains a \*\*Needs your review\*\* list' "R12: the digest gains a Needs your review list"
skill_has '^Needs your review: ' "R12: the digest block shows the Needs your review line"
skill_has 'ask ONCE with AskUserQuestion, the question starting `\[owner-gate\]`, with the options approve, change or resolve per item' "R12: one [owner-gate] AskUserQuestion with approve/change/resolve per item"
skill_has '\*\*Complete only when nothing is parked\.\*\*' "R12: complete only when nothing is parked"
skill_has 'set the registry row to `needs_human` and do not archive the task file until the owner answers' "R12: otherwise needs_human and no archive until the owner answers"
skill_has 'Record each answer as a ledger `decision` entry' "R12: owner answers are recorded as ledger decision entries"
skill_has 'only when nothing is parked, set `status: complete`' "R12: Completion step 2 sets complete only when nothing is parked"
skill_has '\*\*What asks or stops in the middle of a run — the only things:\*\*' "R12: the list of the only mid-run asks exists"
skill_has 'the explicit go .*the critical questions asked before the go, the Permission Check .*and the Session Budget yield' "R12: the only mid-run asks are go, pre-go questions, Permission Check, Session Budget yield"
skill_has 'does not override this' "R12: a template step saying ask does not override the rule"
skill_has 'Neither mode asks in the middle of a run' "R12: both modes behave the same"
skill_has 'Parked phases do not hold Completion back: it runs for the finished work' "R12: Gated loop runs Completion for finished work"
skill_has 'Completion runs for the finished work even when a parked phase remains' "R12: Completion text runs for finished work with parked phases"
skill_has 'run Completion for the finished work and the end review' "R12: Auto loop goes to Completion then the end review"
skill_lacks 'ask the owner once, when no ready phase remains' "R12: old 'ask the owner once, when no ready phase remains' gone"
skill_lacks 'Ask the owner ONCE, when no ready phase remains' "R12: old Step C ask-once wording gone"
skill_lacks 'do not proceed to Completion until they are cleared' "R12: old Completion wait for parked phases gone"
skill_lacks 'gate the human only when no ready phase remains' "R12: old Auto loop gate gone"
skill_lacks 'ask the owner once \(Step C' "R12: old Gated loop ask-once gone"

# Verifier advisories (task 20261226-015654)
skill_has 'Parallel batch mixed results.*a ❌ that is not a classifier-confirmed external block goes up the retry ladder and then Rabbit Hole Prevention; only a classifier-confirmed block is parked' "ADV H-1: parallel batch parks only a classifier-confirmed block"
skill_lacks 'on any ❌, park that phase' "ADV H-1: old parallel batch park-any-failure wording gone"
guide_has() {
  if grep -qE "$1" "$GUIDE_SRC" 2>/dev/null; then ok "$2"; else fail "$2"; fi
}
guide_has 'On ❌ failure \| Retries up the ladder, then Rabbit Hole Prevention; only a classifier-confirmed external block parks' "ADV H-2: GUIDE table row, only a confirmed block parks"
guide_lacks 'On ❌ failure \| Parks the phase' "ADV H-2: GUIDE old parks-the-phase row gone"
guide_lacks 'A blocker is caused by this task' "ADV H-2: GUIDE no own-changes park reason"
skill_has 'A failed verification \(a `✗` in Test & Verify or Job Verification\) does not follow this ladder; it follows the fix-phase rule' "ADV H-3: the warning branch names the failed-verification exception"
skill_has 'A fix phase inherits the declared outputs and manifest coverage of the phases its failing criterion needs; an inserted phase may declare outputs only under the project root and not over an existing file, otherwise it is parked' "ADV H-4: a fix phase inherits outputs, an inserted phase stays under the root"
skill_has 'the question is still asked once, BEFORE archiving; the registry stays `needs_human` until the answer' "ADV H-5: the end review question comes before the archive"
skill_has 'the affected phase is re-run before archiving' "ADV H-5: a changed decision re-runs the phase before archiving"
skill_lacks 'the task is `complete` and archived as usual' "ADV H-5: old archive-first wording gone"
skill_has 'a template `human` step, a phase marked `owner gate`' "ADV H-6: the mid-run rule names the template human step"
skill_has 'A template `human` step \(a phase marked `owner gate`\) is not manifest-checked' "ADV H-6: the manifest check names the template human step"
skill_lacks 'A `\[human\]` phase is not manifest-checked' "ADV H-6: old [human] phase wording gone"
file_has "$WF_SRC" 'its `review:` question is asked in the end review, not mid-run' "ADV H-6: task-workflow human step is parked, question asked in the end review"
guide_has 'still `pending` or `awaiting_go` is re-presented and waits for `go`' "ADV H-7: GUIDE resume row re-presents an awaiting_go plan"
skill_lacks 'use the Step C park prompt' "R12: old verification-gap park prompt gone"
skill_has 'whose end review is still unanswered re-presents that review' "R12: resume re-presents an unanswered end review"
# R9 guards still present after R12
skill_has 'the Permission Check \(a denied registry' "R12 guard: the Permission Check stays among the mid-run asks"
skill_has 'Never lower or remove an acceptance criterion' "R12 guard: ACs are never lowered"
skill_has "An agent's report is a claim, not proof" "R12 guard: a report is a claim, not proof"
file_has "$GUIDE_SRC" 'the review at the end' "R12 GUIDE: describes the review at the end"
file_has "$GUIDE_SRC" 'Needs your review' "R12 GUIDE: mentions the Needs your review list"
guide_lacks 'Pause for approval unless pre-approved' "R12 GUIDE: old MCP pause row gone"
guide_lacks 'gates you once when nothing else can run' "R12 GUIDE: old mid-run gate wording gone"
file_has "$README_SRC" 'review at the end' "R12 README: describes the review at the end"

# ── 5. Installed skill sync ───────────────────────────────────────────────────
echo ""
echo "5. Installed skill sync"

if [ "$SKILL_SRC" != "$SKILL_SRC_DEFAULT" ]; then
  ok "installed-parity check skipped: SKILL_SRC is overridden ($SKILL_SRC)"
elif [ -f "$SKILL_INSTALLED" ]; then
  ok "installed SKILL.md exists (~/.claude/skills/)"
  # The source holds placeholders; compare the installed copy with the filled-in source.
  FILL="$(dirname "$SKILL_SRC")/../../fill.sh"
  if ! "$FILL" "$SKILL_SRC" - >/dev/null 2>&1; then
    fail "fill.sh failed — is local.env set up? (see local.env.example)"
  elif cmp -s <("$FILL" "$SKILL_SRC" -) "$SKILL_INSTALLED" 2>/dev/null; then
    ok "installed SKILL.md matches ai-toolbox source"
  else
    fail "installed SKILL.md is stale — run: cd $HOME/apps/ai-toolbox && ./sync.sh"
  fi
else
  fail "installed SKILL.md not found at $SKILL_INSTALLED"
fi

# ── 8. Cursor ↔ Claude permission parity ──────────────────────────────────────
echo ""
echo "8. Cursor ↔ Claude permission parity"

SYNC_SCRIPT="$PROJECT_ROOT/scripts/sync-cursor-claude-permissions.sh"
CURSOR_CLI="$PROJECT_ROOT/.cursor/cli.json"
CLAUDE_SETTINGS="$PROJECT_ROOT/.claude/settings.json"

if [[ -f "$SYNC_SCRIPT" ]]; then
  ok "sync-cursor-claude-permissions.sh exists"
else
  fail "sync script missing at $SYNC_SCRIPT"
fi

if [[ -f "$CURSOR_CLI" ]] && grep -q '"deny": \[\]' "$CURSOR_CLI"; then
  ok "cli.json has permissions.deny array (schema required)"
else
  fail "cli.json missing permissions.deny array"
fi

for pattern in "Shell(rm)" "Shell(mv)" "Write($HOME/apps/ai-console/.orchestrate/**)"; do
  if grep -qF "$pattern" "$CURSOR_CLI" 2>/dev/null; then
    ok "cli.json allows: $pattern"
  else
    fail "cli.json missing: $pattern"
  fi
done

if [[ -f "$CLAUDE_SETTINGS" ]]; then
  for pattern in "Bash(rm:*)" "Bash(mv:*)" "Bash(chmod +x:*)" "Edit(~/apps/ai-console/.orchestrate/**)"; do
    if grep -qF "$pattern" "$CLAUDE_SETTINGS" 2>/dev/null; then
      ok "claude settings has: $pattern"
    else
      fail "claude settings missing: $pattern"
    fi
  done
else
  fail "claude settings missing at $CLAUDE_SETTINGS"
fi

CURSOR_GLOBAL="$HOME/.cursor/cli-config.json"
if [[ -f "$CURSOR_GLOBAL" ]]; then
  if grep -qF '"Shell(git push)"' "$CURSOR_GLOBAL" 2>/dev/null; then
    fail "global cli-config still allows Shell(git push) — remove for Claude ask parity"
  else
    ok "global cli-config: git push not on allow list"
  fi
  if grep -qF '"Shell(chmod)"' "$CURSOR_GLOBAL" 2>/dev/null && \
     grep '"Shell(chmod)"' "$CURSOR_GLOBAL" | grep -q deny; then
    fail "global cli-config still denies Shell(chmod) broadly — blocks chmod +x under tend"
  else
    ok "global cli-config: no broad Shell(chmod) deny"
  fi
else
  fail "global cli-config missing at $CURSOR_GLOBAL"
fi

if [[ -x "$SYNC_SCRIPT" ]] || [[ -f "$SYNC_SCRIPT" ]]; then
  if bash "$SYNC_SCRIPT" --check 2>/dev/null; then
    ok "sync --check passes (cli.json matches manifest)"
  else
    fail "sync --check failed — run: bash scripts/sync-cursor-claude-permissions.sh"
  fi
fi

# ── 9. Orchestrate skill — recent pipeline + launchd defaults ─────────────────
echo ""
echo "9. Orchestrate skill — pipeline + launchd defaults"

RUN_JOB_SRC="$HOME/apps/ai-toolbox/skills/task-orchestrate/bin/run-job.sh"
AGENT_EXAMPLE="$HOME/apps/ai-toolbox/skills/task-orchestrate/bin/agent.conf.example"
WORKFLOW_DOC="$PROJECT_ROOT/docs/orchestrate-inbox-workflow.md"
ENQUEUE_ANALYZER="$PROJECT_ROOT/.orchestrate/bin/enqueue-analyzer-daily.sh"
ENQUEUE_WIKI="$PROJECT_ROOT/.orchestrate/bin/enqueue-wiki-ingest-daily.sh"

skill_has '\| `inbox go` \|' "invocation table includes inbox go"
skill_has '\| `inbox go auto` \|' "invocation table includes inbox go auto"
skill_has 'improvements-only' "inbox mode supports improvements-only triage"
skill_has 'source: self' "T-2 handles source: self inbox items"
skill_has 'awaiting_go.*tasks are never auto-executed' "T-4 awaiting_go skipped in tend go auto queue drain"
skill_has 'parallel batches of up to 3' "T-4 tend go auto dispatches parallel batches of 3"
skill_has 'TASK RESULT' "parallel batch subagent returns TASK RESULT block"
skill_has 'tend go auto <ID>' "invocation modes includes targeted single-task mode"
skill_has 'Do \*\*not\*\* append to `skill-improvement-backlog.md`' "completion routes suggestions to inbox not backlog"
skill_has 'inbox/improvement-' "self-improvement writes to inbox/ (not gated/)"

if [[ -f "$RUN_JOB_SRC" ]] && grep -q 'TEND_MODE="\${TEND_MODE:-go auto}"' "$RUN_JOB_SRC" 2>/dev/null; then
  ok "run-job.sh defaults TEND_MODE to go auto"
else
  fail "run-job.sh missing TEND_MODE default (go auto)"
fi

if [[ -f "$RUN_JOB_SRC" ]] && grep -q 'tend_prompt' "$RUN_JOB_SRC" && grep -q 'go_auto' "$RUN_JOB_SRC"; then
  ok "run-job.sh maps TEND_MODE to tend prompts"
else
  fail "run-job.sh missing TEND_MODE prompt mapping"
fi

if [[ -f "$RUN_JOB_SRC" ]] && grep -q 'NO --force' "$RUN_JOB_SRC"; then
  ok "run-job.sh documents no --force for unattended tend"
else
  fail "run-job.sh missing no --force safety comment"
fi

if [[ -f "$AGENT_EXAMPLE" ]] && grep -qE 'TEND_MODE=.*go auto' "$AGENT_EXAMPLE"; then
  ok "agent.conf.example defaults TEND_MODE to go auto"
else
  fail "agent.conf.example missing TEND_MODE=go auto"
fi

for script in "$ENQUEUE_ANALYZER" "$ENQUEUE_WIKI"; do
  base="$(basename "$script")"
  if [[ -f "$script" ]] && grep -q 'run-job.sh" tend' "$script"; then
    ok "$base triggers immediate tend after enqueue"
  else
    fail "$base missing run-job.sh tend trigger"
  fi
done

if [[ -f "$WORKFLOW_DOC" ]] && grep -q 'TEND_MODE' "$WORKFLOW_DOC"; then
  ok "orchestrate-inbox-workflow.md documents TEND_MODE"
else
  fail "orchestrate-inbox-workflow.md missing TEND_MODE documentation"
fi

# T-1 simulation: deferred inbox file must not set NEED_ACTION (isolated temp inbox)
TMP_INBOX=$(mktemp -d "${TMPDIR:-/tmp}/orch-t1-sim.XXXXXX")
mkdir -p "$TMP_INBOX/gated"
DEFERRED="$TMP_INBOX/deferred-test.md"
ACTIVE="$TMP_INBOX/active-test.md"
echo 'deferred_at: 2026-06-19T00:00:00Z' > "$DEFERRED"
echo '# active test' > "$ACTIVE"
NEED=0
for f in "$TMP_INBOX"/*.md "$TMP_INBOX"/gated/*.md; do
  [[ -f "$f" ]] || continue
  grep -qE '^deferred_at:' "$f" 2>/dev/null && continue
  NEED=1
  break
done
if [[ "$NEED" -eq 1 ]]; then
  ok "T-1 deferred_at simulation skips deferred files"
else
  fail "T-1 deferred_at simulation — only deferred files present but NEED_ACTION=1 expected with active file"
fi

# Re-run with only deferred — NEED should stay 0
rm -f "$ACTIVE"
NEED=0
for f in "$TMP_INBOX"/*.md "$TMP_INBOX"/gated/*.md; do
  [[ -f "$f" ]] || continue
  grep -qE '^deferred_at:' "$f" 2>/dev/null && continue
  NEED=1
  break
done
rm -rf "$TMP_INBOX"
if [[ "$NEED" -eq 0 ]]; then
  ok "T-1 deferred-only inbox does not trigger action"
else
  fail "T-1 deferred-only inbox incorrectly triggers action"
fi

if [[ "$NEED" -eq 0 ]]; then
  ok "T-1 deferred-only inbox does not trigger action"
else
  fail "T-1 deferred-only inbox incorrectly triggers action"
fi

# ── 10. History tab — MANIFEST + disk fallback ────────────────────────────────
echo ""
echo "10. History tab — MANIFEST + disk fallback"

MONITOR_SERVER="$MONITOR_DIR/server.js"
MANIFEST="$PROJECT_ROOT/orchestrate-history/MANIFEST.md"
HISTORY_DIR="$PROJECT_ROOT/orchestrate-history"

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'loadHistoryEntries' "$MONITOR_SERVER"; then
  ok "monitor server scans orchestrate-history/ for on-disk archives"
else
  fail "monitor server missing loadHistoryEntries disk fallback"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'findHistoryEntry' "$MONITOR_SERVER"; then
  ok "monitor server links registry rows via findHistoryEntry"
else
  fail "monitor server missing findHistoryEntry"
fi

skill_has 'Self-check before marking complete' "Completion requires MANIFEST self-check"

skill_has 'Top-level files_changed \(mandatory when non-empty\)' "Inline phase execution requires writing a top-level files_changed: line"
skill_has 'Pre-archive files_changed self-check' "Completion has a pre-archive check that a top-level files_changed: line exists when any phase changed files"

if [[ -f "$MANIFEST" ]]; then
  BAD_LINES=$(grep -vE '^#|^$|^---$|^[0-9]{4}-[0-9]{2}-[0-9]{2} \|' "$MANIFEST" | grep -E '^[[:space:]]*(\||-|[0-9]{8}-)' || true)
  if [[ -z "$BAD_LINES" ]]; then
    ok "MANIFEST.md has no malformed lines"
  else
    fail "MANIFEST.md has malformed lines (expected YYYY-MM-DD | filename | summary | tags)"
    echo "$BAD_LINES" | head -5 | sed 's/^/      /'
  fi

  ORPHAN=0
  for f in "$HISTORY_DIR"/*.md; do
    [[ -f "$f" ]] || continue
    base="$(basename "$f")"
    [[ "$base" == "MANIFEST.md" ]] && continue
    if ! grep -qF "$base" "$MANIFEST"; then
      ORPHAN=$((ORPHAN + 1))
    fi
  done
  if [[ "$ORPHAN" -eq 0 ]]; then
    ok "every orchestrate-history archive is listed in MANIFEST.md"
  else
    fail "$ORPHAN archive file(s) missing from MANIFEST.md"
  fi
else
  fail "MANIFEST.md missing at $MANIFEST"
fi

# ── 11. Monitor inbox gated/ + History visibility guardrails ─────────────────
echo ""
echo "11. Monitor inbox gated/ + History visibility guardrails"

MONITOR_INDEX="$MONITOR_DIR/index.html"

if [[ -f "$MONITOR_SERVER" ]] && grep -q "entry.name === 'gated'" "$MONITOR_SERVER"; then
  ok "monitor handleInbox scans inbox/gated/ subdirectory"
else
  fail "monitor handleInbox missing inbox/gated/ scan"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'HISTORY_REGISTRY_ALIASES' "$MONITOR_SERVER"; then
  ok "monitor server defines HISTORY_REGISTRY_ALIASES for duplicate registry IDs"
else
  fail "monitor server missing HISTORY_REGISTRY_ALIASES"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'seenFiles.has' "$MONITOR_SERVER"; then
  ok "monitor buildHistoryRows dedupes by archive filename (seenFiles)"
else
  fail "monitor buildHistoryRows missing seenFiles dedupe"
fi

if [[ -f "$MONITOR_INDEX" ]] && grep -q "replace(/\\[_-\\]/g, ' ')" "$MONITOR_INDEX"; then
  ok "History search normalizes hyphens/underscores (sy promotion → sy-promotion)"
else
  fail "History search missing hyphen normalization in index.html"
fi

if [[ -f "$MONITOR_INDEX" ]] && grep -q 'historyDateRange' "$MONITOR_INDEX" && grep -q 'setHistoryDateRange' "$MONITOR_INDEX" && grep -q 'isDailyHistoryRow' "$MONITOR_INDEX"; then
  ok "History tab has date-range filters (Today/7d/30d/All/Daily) for discoverability"
else
  fail "History tab missing date-range filter chips (historyDateRange)"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'resolveHistoryDatetime' "$MONITOR_SERVER"; then
  ok "monitor server emits dateIso via resolveHistoryDatetime (no UTC-midnight date-only bug)"
else
  fail "monitor server missing resolveHistoryDatetime for History date column"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'last_activity is when the task finished' "$MONITOR_SERVER"; then
  ok "resolveHistoryDatetime prefers last_activity before archive filename timestamp"
else
  fail "resolveHistoryDatetime missing last_activity-before-filename-ts fix"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'buildCompletionHints' "$MONITOR_SERVER"; then
  ok "monitor buildCompletionHints infers completion time from heartbeat/logs"
else
  fail "monitor server missing buildCompletionHints for History timestamps"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'isFutureTimestamp' "$MONITOR_SERVER" && grep -q 'isFutureTimestamp(filenameIso)' "$MONITOR_SERVER"; then
  ok "resolveHistoryDatetime rejects future archive filename timestamps"
else
  fail "monitor server missing isFutureTimestamp guard on archive filename"
fi

if [[ -f "$MONITOR_INDEX" ]] && grep -q 'parseIsoUtc' "$MONITOR_INDEX"; then
  ok "History client parses dateIso as UTC via parseIsoUtc"
else
  fail "monitor index.html missing parseIsoUtc for History timestamps"
fi

SKILL_SRC="${SKILL_SRC:-$SKILL_SRC_DEFAULT}"
if [[ -f "$SKILL_SRC" ]] && grep -q 'COMPLETED_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"' "$SKILL_SRC"; then
  ok "Completion mandates COMPLETED_AT via date -u (no rounded placeholders)"
else
  fail "SKILL.md missing COMPLETED_AT timestamp contract in Completion"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'isDateOnlyArchiveFilename' "$MONITOR_SERVER"; then
  ok "resolveHistoryDatetime skips date-only noon for bare registry task ids"
else
  fail "monitor server missing isDateOnlyArchiveFilename guard"
fi

if [[ -f "$MONITOR_INDEX" ]] && grep -q 'row.dateIso' "$MONITOR_INDEX"; then
  ok "History client enrichHistoryRows trusts server dateIso when present"
else
  fail "History client missing dateIso-first display logic"
fi

skill_has 'No duplicate registry rows' "Completion §1 warns against duplicate registry rows"
skill_has 'project slug' "Completion §1 requires cross-project summaries include project slug"

# ── 12. Tend session limit — runner fallback + monitor throttle ───────────────
echo ""
echo "12. Tend session limit — runner fallback + monitor throttle"

if [[ -f "$RUN_JOB_SRC" ]] && grep -q 'run_with_fallback' "$RUN_JOB_SRC"; then
  ok "run-job.sh falls back to alternate runner on session limit"
else
  fail "run-job.sh missing run_with_fallback"
fi

if [[ -f "$RUN_JOB_SRC" ]] && grep -q 'log_heartbeat' "$RUN_JOB_SRC" && grep -q 'both runners session-limited' "$RUN_JOB_SRC"; then
  ok "run-job.sh logs both-runners session-limited to heartbeat"
else
  fail "run-job.sh missing heartbeat log for session limit deferral"
fi

if [[ -f "$RUN_JOB_SRC" ]] && grep -q 'classify_agent_result' "$RUN_JOB_SRC"; then
  ok "run-job.sh classifies agent output (ok/session_limit/connection_lost)"
else
  fail "run-job.sh missing classify_agent_result"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'tendThrottleHint' "$MONITOR_SERVER"; then
  ok "monitor server detects tend session throttle from heartbeat"
else
  fail "monitor server missing tendThrottleHint"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'throttled' "$MONITOR_SERVER"; then
  ok "monitor launchd status can show throttled when session-limited"
else
  fail "monitor server missing throttled launchd status"
fi

if [[ -f "$MONITOR_INDEX" ]] && grep -q "throttled" "$MONITOR_INDEX"; then
  ok "monitor UI styles throttled launchd badge"
else
  fail "monitor index.html missing throttled badge styling"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'parseTendHealth' "$MONITOR_SERVER"; then
  ok "monitor server parses tend execution health from heartbeat logs"
else
  fail "monitor server missing parseTendHealth"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q '/api/tend-status' "$MONITOR_SERVER"; then
  ok "monitor exposes GET /api/tend-status for tend health"
else
  fail "monitor server missing /api/tend-status route"
fi

if [[ -f "$MONITOR_INDEX" ]] && grep -q 'tend-health-banner' "$MONITOR_INDEX"; then
  ok "monitor dashboard shows tend health attention banner"
else
  fail "monitor index.html missing tend-health-banner"
fi

if bash "$PROJECT_ROOT/.orchestrate/tests/test-run-job.sh" >/dev/null 2>&1; then
  ok "test-run-job.sh suite passes (session limit fallback)"
else
  fail "test-run-job.sh failed — run .orchestrate/tests/test-run-job.sh"
fi

if [[ -f "$MONITOR_INDEX" ]] && grep -q 'renderRunnerStatus' "$MONITOR_INDEX"; then
  ok "monitor header shows runner + Cursor IDE status"
else
  fail "monitor index.html missing renderRunnerStatus for runner/IDE badge"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q '/api/agent-status' "$MONITOR_SERVER"; then
  ok "monitor exposes /api/agent-status for runner + IDE"
else
  fail "monitor server missing /api/agent-status endpoint"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'isCursorIdeRunning' "$MONITOR_SERVER"; then
  ok "monitor checks Cursor IDE process (pgrep Cursor)"
else
  fail "monitor server missing isCursorIdeRunning"
fi

if [[ -f "$MONITOR_INDEX" ]] && grep -q 'fetchAgentStatus' "$MONITOR_INDEX" && grep -q 'id="runner-status"' "$MONITOR_INDEX"; then
  ok "monitor header fetches runner + IDE status on refresh"
else
  fail "monitor index.html missing fetchAgentStatus or runner-status badge"
fi

if [[ -f "$MONITOR_INDEX" ]] && grep -q 'IDE ✓' "$MONITOR_INDEX" && grep -q 'IDE ✗' "$MONITOR_INDEX"; then
  ok "monitor runner badge shows IDE up/down labels"
else
  fail "monitor index.html missing IDE ✓/✗ runner badge labels"
fi

# ── 13. Tend health surfacing + inbox processed_as guardrails ─────────────────
echo ""
echo "13. Tend health surfacing + inbox processed_as guardrails"

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'tendIssues' "$MONITOR_SERVER"; then
  ok "monitor /api/tasks exposes attention.tendIssues"
else
  fail "monitor server missing tendIssues on /api/tasks"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'isCompletedInboxFile' "$MONITOR_SERVER" && grep -q 'processed_as' "$MONITOR_SERVER"; then
  ok "monitor excludes processed_as inbox stubs from /api/inbox"
else
  fail "monitor server missing processed_as inbox filtering"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'syntax error near unexpected token' "$MONITOR_SERVER"; then
  ok "monitor parseTendHealth detects run-job syntax errors"
else
  fail "monitor server missing syntax-error tend health pattern"
fi

if [[ -f "$RUN_JOB_SRC" ]] && grep -q 'bash -n.*BASH_SOURCE' "$RUN_JOB_SRC"; then
  ok "run-job.sh self-validates syntax at startup (prevents launchd exit 512)"
else
  fail "run-job.sh missing startup syntax self-check"
fi

MONITOR_TEST="$HOME/apps/ai-toolbox/skills/task-orchestrate/monitor/tests/server.test.js"
if [[ -f "$MONITOR_TEST" ]] && grep -q 'stale tend lock' "$MONITOR_TEST" && grep -q 'tendIssues when session limited' "$MONITOR_TEST"; then
  ok "monitor server.test.js covers stale lock + tendIssues integration"
else
  fail "monitor server.test.js missing stale lock or tendIssues tests"
fi

# ── 14. History timestamps + stale inbox dashboard guardrails ───────────────────
echo ""
echo "14. History timestamps + stale inbox dashboard guardrails"

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'last_activity is when the task finished' "$MONITOR_SERVER"; then
  ok "resolveHistoryDatetime prefers last_activity before archive filename timestamp"
else
  fail "resolveHistoryDatetime missing last_activity-before-filename-ts fix"
fi

if [[ -f "$SKILL_SRC" ]] && grep -q 'COMPLETED_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"' "$SKILL_SRC"; then
  ok "Completion mandates COMPLETED_AT via date -u (no rounded placeholders)"
else
  fail "SKILL.md missing COMPLETED_AT timestamp contract in Completion"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q "path.join(inboxDir, 'processed', path.basename(filename))" "$MONITOR_SERVER"; then
  ok "monitor hides inbox root files duplicated in processed/"
else
  fail "monitor server missing processed/ duplicate basename filter"
fi

if [[ -f "$PROJECT_ROOT/scripts/backfill-registry-last-activity.js" ]]; then
  ok "backfill-registry-last-activity.js exists"
else
  fail "scripts/backfill-registry-last-activity.js missing"
fi

# Resolve a node binary robustly: PATH first, then common install locations. The
# tend/launchd environment runs with a minimal PATH (/usr/bin:/bin:/usr/sbin:/sbin)
# that omits ~/.local/bin, so `command -v node` failed there and this check reported
# a bogus exit-127 "failure" even though the test itself is green. Node genuinely
# absent = documented skip (counts as ok), never a hard fail.
NODE_BIN=""
if command -v node >/dev/null 2>&1; then
  NODE_BIN="$(command -v node)"
else
  for _cand in "$HOME/.local/bin/node" /usr/local/bin/node /opt/homebrew/bin/node; do
    [[ -x "$_cand" ]] && { NODE_BIN="$_cand"; break; }
  done
fi
if [[ -z "$NODE_BIN" ]]; then
  ok "backfill-registry-last-activity tests skipped — node unavailable in this environment (documented)"
elif "$NODE_BIN" --test "$PROJECT_ROOT/scripts/backfill-registry-last-activity.test.js" >/dev/null 2>&1; then
  ok "backfill-registry-last-activity tests pass"
else
  fail "backfill-registry-last-activity.test.js failed"
fi

if [[ -f "$MONITOR_TEST" ]] && grep -q 'prefers registry last_activity over batch archive filename' "$MONITOR_TEST"; then
  ok "monitor server.test.js covers batch archive vs last_activity History dateIso"
else
  fail "monitor server.test.js missing batch archive History dateIso test"
fi

if [[ -f "$SKILL_SRC" ]] && grep -q 'cleanup-stale-inbox.sh' "$SKILL_SRC"; then
  ok "T-1 documents cleanup-stale-inbox.sh stale inbox auto-cleanup"
else
  fail "SKILL.md missing cleanup-stale-inbox.sh in T-1 pre-flight"
fi

if [[ -x "$PROJECT_ROOT/.orchestrate/bin/cleanup-stale-inbox.sh" ]]; then
  ok "cleanup-stale-inbox.sh installed and executable"
else
  fail ".orchestrate/bin/cleanup-stale-inbox.sh missing or not executable"
fi

if [[ -f "$MONITOR_SERVER" ]] && grep -q 'extractInboxTaskIds' "$MONITOR_SERVER" && grep -q 'completeTaskIds' "$MONITOR_SERVER"; then
  ok "monitor isCompletedInboxFile filters registry-complete task IDs"
else
  fail "monitor server missing registry-complete inbox filter"
fi

if [[ -f "$MONITOR_TEST" ]] && grep -q 'registry-complete task ID must not appear' "$MONITOR_TEST"; then
  ok "monitor server.test.js covers registry-complete inbox filter"
else
  fail "monitor server.test.js missing registry-complete inbox test"
fi

if [[ -f "$MONITOR_TEST" ]] && grep -q 'registry-complete task ID must not appear' "$MONITOR_TEST"; then
  ok "monitor server.test.js covers registry-complete inbox filter"
else
  fail "monitor server.test.js missing registry-complete inbox test"
fi

# ── 12. BC0E blocked-task handling (first-pass + requeue) ─────────────────────
echo ""
echo "12. BC0E blocked-task handling"

skill_has 'First-Pass Auto-Resolution Check' "SKILL.md documents first-pass auto-resolution before needs_human"
skill_has 'requeue-unblocked' "SKILL.md documents requeue-unblocked.sh preflight"
skill_has 'needs:' "SKILL.md documents structured needs/why/to_clear human ask"

for script in first-pass-auto-resolve.sh requeue-unblocked.sh; do
  if [[ -f "$PROJECT_ROOT/.orchestrate/bin/$script" ]]; then
    ok ".orchestrate/bin/$script exists"
    if bash -n "$PROJECT_ROOT/.orchestrate/bin/$script" 2>/dev/null; then
      ok "bash -n $script clean"
    else
      fail "bash -n $script syntax error"
    fi
  else
    fail ".orchestrate/bin/$script missing"
  fi
done

if grep -q 'requeue-unblocked.sh' "$PROJECT_ROOT/.orchestrate/bin/run-job.sh" 2>/dev/null; then
  ok "run-job.sh invokes requeue-unblocked.sh in tend preflight"
else
  fail "run-job.sh missing requeue-unblocked.sh preflight call"
fi

# Fixture: first-pass C2 on deferral language (non-EXTERNAL task)
FP_FIXTURE="$(mktemp -d)"
mkdir -p "$FP_FIXTURE/.orchestrate/tasks"
cat > "$FP_FIXTURE/.orchestrate/tasks/fixture-defer.md" << 'EOF'
id: fixture-defer
mode: auto
blockers: deferred to platform team — not a blocker for this task
EOF
if bash "$PROJECT_ROOT/.orchestrate/bin/first-pass-auto-resolve.sh" "$FP_FIXTURE" fixture-defer 2>/dev/null | grep -q 'C2'; then
  ok "first-pass-auto-resolve C2 fixture resolves deferral language"
else
  fail "first-pass-auto-resolve C2 fixture did not resolve"
fi
rm -rf "$FP_FIXTURE"

# ── Mandatory self-resolution before needs_human (0AD6) ─────────────────────────
skill_has 'MANDATORY before writing' "SKILL.md mandates self-resolution before needs_human (first-pass)"
skill_has 'MANDATORY — T-4' "SKILL.md mandates self-resolution on T-4 second-pass branch"
skill_has 'Human-Only Block Classifier' "SKILL.md defines the Human-Only Block Classifier"
skill_has 'NOT valid blockers' "SKILL.md enumerates NOT-valid (locally-executable) blockers"
skill_has 'cross.?project file write' "SKILL.md names cross-project write as not-a-block"
skill_has 'reversible settings/config write' "SKILL.md names reversible config write as not-a-block"

# Regression fixtures: 59FA-like (cross-project write) and 1EC4-like (settings.json write)
# must NOT be classified needs_human — first-pass C6 resolves them.
SR_FIXTURE="$(mktemp -d)"
mkdir -p "$SR_FIXTURE/.orchestrate/tasks"
cat > "$SR_FIXTURE/.orchestrate/tasks/sr-59fa.md" << 'EOF'
id: sr-59fa
mode: auto
### Phase 2
status: x failed
blockers: blocked — cross-project write to INDEX.md not allowed under go-auto
EOF
cat > "$SR_FIXTURE/.orchestrate/tasks/sr-1ec4.md" << 'EOF'
id: sr-1ec4
mode: auto
### Phase 1
status: x failed
blockers: settings.json write hard-gated under go-auto
EOF
cat > "$SR_FIXTURE/.orchestrate/tasks/sr-kube.md" << 'EOF'
id: sr-kube
mode: auto
blocked_on: EXTERNAL
### Phase 4
status: x failed
blockers: requires live kubectl apply + load-ramp; no kubectl in env
EOF
cat > "$SR_FIXTURE/.orchestrate/tasks/sr-cred.md" << 'EOF'
id: sr-cred
mode: auto
### Phase 1
status: x failed
blockers: needs missing credential / human approval to access prod secret
EOF

FPS="$PROJECT_ROOT/.orchestrate/bin/first-pass-auto-resolve.sh"
if bash "$FPS" "$SR_FIXTURE" sr-59fa 2>/dev/null | grep -q 'C6'; then
  ok "first-pass C6: 59FA-like cross-project write is self-resolvable (not needs_human)"
else
  fail "first-pass C6: 59FA-like cross-project write was NOT auto-resolved"
fi
if bash "$FPS" "$SR_FIXTURE" sr-1ec4 2>/dev/null | grep -q 'C6'; then
  ok "first-pass C6: 1EC4-like settings.json write is self-resolvable (not needs_human)"
else
  fail "first-pass C6: 1EC4-like settings.json write was NOT auto-resolved"
fi
if bash "$FPS" "$SR_FIXTURE" sr-kube >/dev/null 2>&1; then
  fail "first-pass C6: genuine EXTERNAL kubectl block was wrongly auto-resolved"
else
  ok "first-pass: genuine EXTERNAL kubectl block stays blocked (exit 1)"
fi
if bash "$FPS" "$SR_FIXTURE" sr-cred >/dev/null 2>&1; then
  fail "first-pass C6: genuine credential/human block was wrongly auto-resolved"
else
  ok "first-pass: genuine credential/human block stays blocked (exit 1)"
fi
rm -rf "$SR_FIXTURE"

# ── 15. Bypass — park blocked tasks until unblocked ─────────────────────────────
echo ""
echo "15. Bypass — park blocked tasks until unblocked"

skill_has 'bypassed_at:' "SKILL.md documents the bypassed_at park marker"
skill_has 'Bypass — park blocked tasks' "SKILL.md has the Bypass section"
skill_has 'Cancelled vs failed' "SKILL.md documents cancelled-vs-failed distinction"
skill_has 'cancelled_at:' "SKILL.md documents cancelled_at: cancel marker"

BYP_BIN="$PROJECT_ROOT/.orchestrate/bin"
if [[ -f "$BYP_BIN/tend-need-action.sh" && -f "$BYP_BIN/requeue-unblocked.sh" ]]; then
  BYP_TMP=$(mktemp -d "${TMPDIR:-/tmp}/orch-bypass.XXXXXX")
  mkdir -p "$BYP_TMP/.orchestrate/tasks" "$BYP_TMP/.orchestrate/logs" "$BYP_TMP/reports"
  cat > "$BYP_TMP/.orchestrate/project.md" <<'PROJEOF'
# Orchestrate — test
## Task Registry
| ID | summary | mode | current_phase | status | last_activity |
|----|---------|------|---------------|--------|---------------|
| 20990101-inbox-PARK | parked external block | auto | 1 | needs_human | 2099-01-01T00:00:00Z |
| 20990101-inbox-NEW0 | not yet evaluated | auto | 1 | needs_human | 2099-01-01T00:00:00Z |
PROJEOF
  printf 'id: 20990101-inbox-PARK\nstatus: needs_human\nbypassed_at: 2099-01-01T00:05:00Z\nbypass_reason: external dep\n### Phase 1\nstatus: x failed\n' > "$BYP_TMP/.orchestrate/tasks/20990101-inbox-PARK.md"
  printf 'id: 20990101-inbox-NEW0\nstatus: needs_human\n### Phase 1\nstatus: x failed\n' > "$BYP_TMP/.orchestrate/tasks/20990101-inbox-NEW0.md"

  NHA="$(bash "$BYP_BIN/tend-need-action.sh" "$BYP_TMP" 2>/dev/null | grep '^NEEDS_HUMAN_ACTIONABLE=' | cut -d= -f2 || true)"
  if [[ "$NHA" == "1" ]]; then
    ok "tend-need-action.sh skips bypassed_at task (only un-parked counted)"
  else
    fail "tend-need-action.sh bypass skip — expected NEEDS_HUMAN_ACTIONABLE=1, got '$NHA'"
  fi

  # AC#1 'at most once': a needs_human task with NO bypassed_at / NO human_resolution
  # is actionable for EXACTLY ONE pass; once the agent writes bypassed_at: it stops
  # counting. Isolate NEW0 in its own registry so the count is unambiguous.
  cat > "$BYP_TMP/.orchestrate/project.md" <<'PROJEOF'
# Orchestrate — test
## Task Registry
| ID | summary | mode | current_phase | status | last_activity |
|----|---------|------|---------------|--------|---------------|
| 20990101-inbox-NEW0 | not yet evaluated | auto | 1 | needs_human | 2099-01-01T00:00:00Z |
PROJEOF
  NHA_BEFORE="$(bash "$BYP_BIN/tend-need-action.sh" "$BYP_TMP" 2>/dev/null | grep '^NEEDS_HUMAN_ACTIONABLE=' | cut -d= -f2 || true)"
  printf 'id: 20990101-inbox-NEW0\nstatus: needs_human\nbypassed_at: 2099-01-01T00:05:00Z\nbypass_reason: external dep\n### Phase 1\nstatus: x failed\n' > "$BYP_TMP/.orchestrate/tasks/20990101-inbox-NEW0.md"
  NHA_AFTER="$(bash "$BYP_BIN/tend-need-action.sh" "$BYP_TMP" 2>/dev/null | grep '^NEEDS_HUMAN_ACTIONABLE=' | cut -d= -f2 || true)"
  if [[ "$NHA_BEFORE" == "1" && "$NHA_AFTER" == "0" ]]; then
    ok "tend-need-action.sh evaluates a needs_human task at most once (actionable→parked)"
  else
    fail "at-most-once eval — expected before=1 after=0, got before='$NHA_BEFORE' after='$NHA_AFTER'"
  fi

  # AC#2: two consecutive runs on a bypassed-only registry both return NEED_ACTION=0.
  cat > "$BYP_TMP/.orchestrate/project.md" <<'PROJEOF'
# Orchestrate — test
## Task Registry
| ID | summary | mode | current_phase | status | last_activity |
|----|---------|------|---------------|--------|---------------|
| 20990101-inbox-PARK | parked external block | auto | 1 | needs_human | 2099-01-01T00:00:00Z |
PROJEOF
  printf 'id: 20990101-inbox-PARK\nstatus: needs_human\nbypassed_at: 2099-01-01T00:05:00Z\nbypass_reason: external dep\n### Phase 1\nstatus: x failed\n' > "$BYP_TMP/.orchestrate/tasks/20990101-inbox-PARK.md"
  bash "$BYP_BIN/tend-need-action.sh" "$BYP_TMP" >/dev/null 2>&1; RUN1=$?
  bash "$BYP_BIN/tend-need-action.sh" "$BYP_TMP" >/dev/null 2>&1; RUN2=$?
  if [[ "$RUN1" -eq 0 && "$RUN2" -eq 0 ]]; then
    ok "tend-need-action.sh stays NEED_ACTION=0 across two consecutive runs on a bypassed task"
  else
    fail "two-run idempotence — expected exit 0/0, got '$RUN1'/'$RUN2'"
  fi

  # AC#4: a `failed` task carrying bypassed_at stays non-actionable (no regression).
  cat > "$BYP_TMP/.orchestrate/project.md" <<'PROJEOF'
# Orchestrate — test
## Task Registry
| ID | summary | mode | current_phase | status | last_activity |
|----|---------|------|---------------|--------|---------------|
| 20990101-inbox-FAIL | hard failed | auto | 1 | failed | 2099-01-01T00:00:00Z |
PROJEOF
  printf 'id: 20990101-inbox-FAIL\nstatus: failed\nbypassed_at: 2099-01-01T00:05:00Z\nbypass_reason: hard fail\n### Phase 1\nstatus: x failed\n' > "$BYP_TMP/.orchestrate/tasks/20990101-inbox-FAIL.md"
  bash "$BYP_BIN/tend-need-action.sh" "$BYP_TMP" >/dev/null 2>&1; RUNF=$?
  if [[ "$RUNF" -eq 0 ]]; then
    ok "tend-need-action.sh keeps a failed+bypassed task non-actionable (no regression)"
  else
    fail "failed-task bypass regression — expected exit 0, got '$RUNF'"
  fi

  # AC: dashboard-cancelled task (failed + cancelled_at:) is terminal/non-actionable.
  cat > "$BYP_TMP/.orchestrate/project.md" <<'PROJEOF'
# Orchestrate — test
## Task Registry
| ID | summary | mode | current_phase | status | last_activity |
|----|---------|------|---------------|--------|---------------|
| 20990101-inbox-CAN | deliberately cancelled | gated | 0 | failed | 2099-01-01T00:00:00Z |
PROJEOF
  printf 'cancelled_at: 2099-01-01T00:05:00Z\ncancel_reason: no longer needed\nid: 20990101-inbox-CAN\n' > "$BYP_TMP/.orchestrate/tasks/20990101-inbox-CAN.md"
  bash "$BYP_BIN/tend-need-action.sh" "$BYP_TMP" >/dev/null 2>&1; RUNC=$?
  if [[ "$RUNC" -eq 0 ]]; then
    ok "tend-need-action.sh keeps a failed+cancelled_at task non-actionable (NEED_ACTION=0)"
  else
    fail "cancelled-task regression — expected exit 0, got '$RUNC'"
  fi

  # Restore the PARK fixture for the unblock assertion below.
  cat > "$BYP_TMP/.orchestrate/project.md" <<'PROJEOF'
# Orchestrate — test
## Task Registry
| ID | summary | mode | current_phase | status | last_activity |
|----|---------|------|---------------|--------|---------------|
| 20990101-inbox-PARK | parked external block | auto | 1 | needs_human | 2099-01-01T00:00:00Z |
PROJEOF

  printf '**Status:** ✅ CONFIRMED\n' > "$BYP_TMP/reports/decision.md"
  printf 'id: 20990101-inbox-PARK\nstatus: needs_human\nrequeue_when_exists: %s/reports/decision.md\nbypassed_at: 2099-01-01T00:05:00Z\nbypass_reason: external dep\n### Phase 1\nstatus: x failed\n' "$BYP_TMP" > "$BYP_TMP/.orchestrate/tasks/20990101-inbox-PARK.md"
  bash "$BYP_BIN/requeue-unblocked.sh" "$BYP_TMP" >/dev/null 2>&1 || true
  if ! grep -qE '^(bypassed_at|bypass_reason):' "$BYP_TMP/.orchestrate/tasks/20990101-inbox-PARK.md" \
     && grep -qE '\| 20990101-inbox-PARK \|.*\| pending \|' "$BYP_TMP/.orchestrate/project.md"; then
    ok "requeue-unblocked.sh clears bypass marker and sets pending"
  else
    fail "requeue-unblocked.sh did not clear marker / set pending"
  fi
  rm -rf "$BYP_TMP"
else
  fail "bypass bin scripts not found under $BYP_BIN"
fi

# ── 16. DEP-SCAN-IMPL — enqueue-time live-overlap scan (20260801-inbox-70BD) ──
echo ""
echo "16. Inbox Mode step 3a — live control plane scan"

skill_has 'Scan the live control plane for overlapping work — same 3 sources and 3 heuristics as' \
  "Plain-text structuring step 5/3a mirrors task-breakdown's scan (same sources/heuristics, no second heuristic set)"
skill_has 'task-breakdown` Step 1b' \
  "step 3a explicitly cites task-breakdown Step 1b rather than reinventing"
skill_has 'Heuristic 1 \(explicit' \
  "step 3a classifies heuristic 1 (explicit ID/title) as the hard-dependency candidate"
skill_has 'heuristic 2 \(Target-path overlap\) and heuristic 3 \(shared resource keywords\) are soft conflicts only' \
  "step 3a classifies heuristics 2/3 as soft conflicts only"
skill_has 'A hard match adds a `blocked_by_ticket:` header to the structured preview' \
  "step 3a wires a hard match into blocked_by_ticket: on the structured preview"
skill_has '⚠ Live overlap <ID/file> \(<status>, <heuristic>\)' \
  "step 3a appends a soft match as a ⚠ Live overlap note, never wired into blocked_by_ticket:"
skill_has 'Optional overlap annotation \(nice-to-have, not required\)' \
  "Scan and display documents the optional overlap annotation and its disposition (included, not required)"

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
echo "── Results ───────────────────────────────────────"
echo "  Passed: $PASS"
echo "  Failed: $FAIL"
echo "──────────────────────────────────────────────────"

[ "$FAIL" -eq 0 ] && echo "  ALL TESTS PASSED" && exit 0
echo "  SOME TESTS FAILED — see above" && exit 1
