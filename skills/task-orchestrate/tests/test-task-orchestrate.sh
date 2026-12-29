#!/usr/bin/env bash
# test-task-orchestrate.sh — control plane + SKILL.md invariants for /task-orchestrate
#
# Run from the ai-toolbox source:
#   bash skills/task-orchestrate/tests/test-task-orchestrate.sh
# Set PROJECT_ROOT to also check that project's control plane and history.
set -euo pipefail

PASS=0
FAIL=0
PROJECT_ROOT="${PROJECT_ROOT:-}"
# A run from a git worktree must set SKILL_SRC to that worktree's SKILL.md; the default is the main checkout.
SKILL_SRC_DEFAULT="$HOME/apps/ai-toolbox/skills/task-orchestrate/SKILL.md"
SKILL_SRC="${SKILL_SRC:-$SKILL_SRC_DEFAULT}"
SKILL_INSTALLED="$HOME/.claude/skills/task-orchestrate/SKILL.md"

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

# ── 1. Control plane layout (only when PROJECT_ROOT is given) ──────────────────
if [ -n "$PROJECT_ROOT" ]; then
  echo ""
  echo "1. Control plane layout"

  for dir in logs tasks; do
    if [ -d "$PROJECT_ROOT/.orchestrate/$dir" ]; then
      ok ".orchestrate/$dir/ exists"
    else
      fail ".orchestrate/$dir/ missing"
    fi
  done

  for section in "## Shared Context" "## Task Registry"; do
    if grep -q "$section" "$PROJECT_ROOT/.orchestrate/project.md" 2>/dev/null; then
      ok "project.md has $section"
    else
      fail "project.md missing $section"
    fi
  done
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
skill_has 'Phase N is always `Test & Verify`' "plan requires mandatory Test & Verify final phase"
skill_has 'Project-local smoke scripts' "verify phase mandates running inbox-referenced smoke scripts"
skill_has 'disqualifies PASS' "critic gate: any ✗ in AC → PARTIAL minimum"
skill_has 'fork-hook verification gate' "critic gate: fork-hook verification non-skippable"
skill_has 'ForkHookVerifier' "fork-spawning phases must verify via ForkHookVerifier, not self-report"
skill_has 'Premium: retry 1.*premium; retry 2.*Rabbit Hole Prevention' "premium retry cap documented (retry 2 → halt)"
skill_has 'confidence-only gate' "critic applies confidence gate for simple/instructional phases"
skill_has '6c \(removed 2026-08-09\)' "§6c marks the wiki-sync auto-enqueue as removed"
skill_has 'mandatory, self-contained, never silent' \
  "§6d heading states it's the mandatory, self-contained, never-silent step"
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

# R7 — resume
skill_has 'covers a context compaction, a crash or a closed session' "R7 resume: covers compaction and crash"
skill_has 'Read the tail of `\.orchestrate/logs/\{ID\}-learned\.md`' "R7 resume: State File & Resume reads the ledger tail"

# R8 — completion
skill_has 'promote every `scope: project` entry' "R8 completion: project-scope ledger entries are promoted"
skill_has 'ONE digest at the end' "R8 completion: one digest at the end"
skill_has 'Digest: decided <n>.*plan changes <n>.*parked <n>.*promoted learnings <n>' "R8 completion: digest carries decided / plan changes / parked / promoted learnings"
skill_has '[Aa]pply the fix-phase rule from \*\*Learning Ledger & Replan\*\*' "R8 completion: the fix-phase rule replaces the gaps gate"
skill_has 'Completion itself stays mandatory' "R8 completion: Completion stays mandatory"

# R9 — guards that must survive the rewrite
skill_has 'An explicit "go" or "go auto" is still required before any execution' "R9 guard: explicit go before any execution"
skill_has '`git push` \(any form\)' "R9 guard: Priority-1 list keeps git push"
skill_has 'kubectl scale\|patch\|rollout\|apply` without `--dry-run`' "R9 guard: Priority-1 list keeps mutating kubectl"
skill_has 'bare `rm` \(any invocation' "R9 guard: Priority-1 list keeps bare rm"
skill_has 'bare `mv` \(any invocation' "R9 guard: Priority-1 list keeps bare mv"
skill_has 'a file write outside the project root' "R9 guard: Priority-1 list keeps write outside project root"
skill_has 'delete or overwrite, push/publish/share, money, privacy, a decision the owner said they want to make' "R9 guard: owner-gate categories listed"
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
file_has "$TPL_DIR/deck.md" '^version: 8$' "R2r2 R11 deck template is version 8"
skill_has 'even when the manifest lists it, for any push' "loose ends: a gated action behind an unanswered approval parks"
skill_has 'unless it depends on an unanswered approval' "loose ends: the pre-run check names that exception"
skill_has 'is not asked again' "loose ends: an answered end-review line is not re-asked"
skill_has 'continue the ID you were running' "loose ends: compaction continues the running task"
file_has "$TPL_DIR/deck.md" 'Skip that mode' "loose ends: deck review fixes do not ask mid-run"
file_has "$TPL_DIR/feature.md" '^version: 6$' "R2r2 R11 feature template is version 6"
file_has "$TPL_DIR/skill.md" '^version: 5$' "R2r2 R11 skill template is version 5"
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
skill_has 'A template `human` step \(a phase marked `owner gate`\) is not manifest-checked and does not park' "R3r3 pre-run check: human phase is not manifest-checked, it does not park"
skill_has 'the classifier.s C6 does not apply to it' "R3r3 agent prompt: out-of-manifest blocker is parked, C6 does not apply"
skill_lacks 'the only routine stop besides the Session Budget yield and MCP gates' "R3r3 old 'only routine stop' wording gone (R12)"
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
skill_has 'Independent phases keep running, dependents wait, the run goes on to the end' "R12: independent phases run, dependents wait, run goes on"
skill_has '\*\*The end review\.\*\* When no ready phase remains, Completion runs for the finished work' "R12: end review after Completion for the finished work"
skill_has 'The digest gains a \*\*Needs your review\*\* list' "R12: the digest gains a Needs your review list"
skill_has '^Needs your review: ' "R12: the digest block shows the Needs your review line"
skill_has 'ask ONCE with AskUserQuestion, the question starting `\[owner-gate\]`, with the options approve, change or resolve per item' "R12: one [owner-gate] AskUserQuestion with approve/change/resolve per item"
skill_has '\*\*Complete only when nothing is parked\.\*\*' "R12: complete only when nothing is parked"
skill_has 'set the registry row to `needs_human` and do not archive the task file until the owner answers' "R12: otherwise needs_human and no archive until the owner answers"
skill_has 'Record each answer as a ledger `decision` entry' "R12: owner answers are recorded as ledger decision entries"
skill_has 'only when nothing is parked, set `status: complete`' "R12: Completion step 2 sets complete only when nothing is parked"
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
skill_has 'or a phase marked `owner gate`\) that says "ask" does not override this' "ADV H-6: the stop rule covers owner gate phases"
skill_lacks 'A `\[human\]` phase is not manifest-checked' "ADV H-6: old [human] phase wording gone"
file_has "$WF_SRC" 'its `review:` question is asked in the end review, not mid-run' "ADV H-6: task-workflow human step question is asked in the end review"
guide_has 'still `pending` or `awaiting_go` is re-presented and waits for `go`' "ADV H-7: GUIDE resume row re-presents an awaiting_go plan"
skill_lacks 'use the Step C park prompt' "R12: old verification-gap park prompt gone"
skill_has 'whose end review is still unanswered re-presents that review' "R12: resume re-presents an unanswered end review"
# R9 guards still present after R12
skill_has 'registry rows: retry once, then stop and ask' "R12 guard: a denied registry Edit still stops and asks"
skill_has 'Never lower or remove an acceptance criterion' "R12 guard: ACs are never lowered"
skill_has "An agent's report is a claim, not proof" "R12 guard: a report is a claim, not proof"
file_has "$GUIDE_SRC" 'the review at the end' "R12 GUIDE: describes the review at the end"
file_has "$GUIDE_SRC" 'Needs your review' "R12 GUIDE: mentions the Needs your review list"
guide_lacks 'Pause for approval unless pre-approved' "R12 GUIDE: old MCP pause row gone"
guide_lacks 'gates you once when nothing else can run' "R12 GUIDE: old mid-run gate wording gone"
file_has "$README_SRC" 'review at the end' "R12 README: describes the review at the end"

# ── 4d. No pauses, preflight up front (task 20261229-174212) ─────────────────
echo ""
echo "4d. No pauses mid-run, preflight before the go"
skill_lacks '[Ss]ession [Bb]udget|BUDGET|SELF_CHECKPOINT|checkpoint-on-stop' "no session budget, self-yield or checkpoint hook"
skill_lacks 'Permission Check' "no Permission Check"
for t in deck feature skill; do
  if grep -qE 'start the question with `\[owner-gate\]`|A "go" is not a yes|goes to the owner first' "$TPL_DIR/$t.md"; then fail "template $t: no mid-run ask"; else ok "template $t: no mid-run ask"; fi
done
file_has "$TPL_DIR/deck.md" 'Asked in the end review' "deck: spec approval and review are asked in the end review"
file_has "$TPL_DIR/feature.md" 'Asked at Preflight, before the go' "feature: spend question is asked before the go"
file_has "$TPL_DIR/skill.md" 'needs: owner answer to human-review' "skill: install and publish wait for the end-review answer"
file_has "$WF_SRC" 'never stops or parks the run' "task-workflow: a human step never stops or parks"
if grep -q 'holds a yes for every human step' "$WF_SRC"; then fail "task-workflow: no yes required for every human step"; else ok "task-workflow: no yes required for every human step"; fi
skill_has '^### Preflight \(before the go\)' "Plan Presentation has a Preflight step"
for item in 'open questions' 'required inputs' 'logins and credentials' 'connectors \(MCP\)' 'downloads$' 'ports$' 'spend cap$' 'gated actions \(see'; do
  skill_has "^- $item" "Preflight lists per phase: ${item%% *}"
done
skill_has 'Check read-only what can be checked' "Preflight checks read-only"
skill_has 'Ask the critical questions before the go, one at a time' "Preflight asks critical questions one at a time before the go"
skill_has 'Write the answers and the check results into the plan' "Preflight answers are written into the plan"
skill_has 'does not start the run: ask that question first' "no run while a critical question is open"
skill_has 'What stops a run — only these three:\*\* the go .*\(\*\*Preflight\*\*\), and the one end review' "only go, preflight questions and end review stop a run"
skill_has 'never stops or parks the run' "a template human step never stops or parks"
skill_has 'write one line under `## Review at end` \(`review:' "a finished-work review goes to the end review"
skill_has 'asked at \*\*Preflight\*\* and covered by the go' "approval and spend questions are asked at preflight"
skill_has 'is parked with `needs: owner answer to <id>`' "an action conditional on a review answer waits"
skill_has 'delete or overwrite, push/publish/share, money, privacy' "delete/push/money/privacy gates kept"
for old in 'tend' 'launchd' 'inbox' 'heartbeat' 'Session Budget' 'Permission Check' '[Pp]ause'; do
  if grep -qiwE "$old" "$GUIDE_SRC"; then fail "GUIDE has no '$old' text"; else ok "GUIDE has no '$old' text"; fi
done
guide_has 'The preflight questions' "GUIDE describes the preflight"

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

# ── 8. Project checks (only when PROJECT_ROOT is given) ───────────────────────
if [ -n "$PROJECT_ROOT" ]; then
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

MANIFEST="$PROJECT_ROOT/orchestrate-history/MANIFEST.md"
HISTORY_DIR="$PROJECT_ROOT/orchestrate-history"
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
fi

# ── 10. Completion + blocked-task rules ───────────────────────────────────────
echo ""
echo "10. Completion + blocked-task rules"
skill_has 'Self-check before marking complete' "Completion requires MANIFEST self-check"
skill_has 'Top-level files_changed \(mandatory when non-empty\)' "Inline phase execution requires writing a top-level files_changed: line"
skill_has 'Pre-archive files_changed self-check' "Completion has a pre-archive check that a top-level files_changed: line exists when any phase changed files"
skill_has 'COMPLETED_AT="\$\(date -u \+%Y-%m-%dT%H:%M:%SZ\)"' "Completion mandates COMPLETED_AT via date -u (no rounded placeholders)"
skill_has 'No duplicate registry rows' "Completion §1 warns against duplicate registry rows"
skill_has 'project slug' "Completion §1 requires cross-project summaries include project slug"
skill_has 'needs:' "SKILL.md documents structured needs/why/to_clear human ask"
skill_has 'Human-Only Block Classifier' "SKILL.md defines the Human-Only Block Classifier"
skill_has 'NOT valid blockers' "SKILL.md enumerates NOT-valid (locally-executable) blockers"
skill_has 'cross.?project file write' "SKILL.md names cross-project write as not-a-block"
skill_has 'reversible settings/config write' "SKILL.md names reversible config write as not-a-block"
skill_has 'bypassed_at:' "SKILL.md documents the bypassed_at park marker"
skill_has 'Cancelled vs failed' "SKILL.md documents cancelled-vs-failed distinction"
skill_has 'cancelled_at:' "SKILL.md documents cancelled_at: cancel marker"

# ── Summary ───────────────────────────────────────────────────────────────────
echo ""
echo "── Results ───────────────────────────────────────"
echo "  Passed: $PASS"
echo "  Failed: $FAIL"
echo "──────────────────────────────────────────────────"

[ "$FAIL" -eq 0 ] && echo "  ALL TESTS PASSED" && exit 0
echo "  SOME TESTS FAILED — see above" && exit 1
