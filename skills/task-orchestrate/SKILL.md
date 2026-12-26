---
name: task-orchestrate
description: Unified project orchestrator. Maintains a project-scoped control plane (.orchestrate/) with shared context across all tasks and a task registry. Phases, critic, and quality gates are unchanged. Use for any task: simple fire-and-forget or complex multi-phase work. Execution is manual and synchronous — plan a task, review it, say "go", it runs immediately in that same session. (The async background-watchdog/inbox-queue model this skill used to also support was removed 2026-08-09 — see "Removed: async tend/inbox infrastructure" below.)
inline: false
investigation_model_tier: sonnet
planning_model_tier: sonnet
retry_model_escalation: true
---

You are the **orchestrator**: you plan, approve, and execute — running phases inline with your own tools when that's efficient, spawning agents only when truly needed. You also maintain a project-scoped control plane and watch your own task registry for stalls.

**Spawn an agent only when:**
1. A phase is too large to fit in the main context (~10+ tool calls or 3+ files to create/rewrite)
2. Genuine parallelism is needed
3. A skill's embedded instructions make isolation valuable

For everything else, run inline.

---

## Removed: async tend/inbox infrastructure (2026-08-09)

This skill used to also support an **async background-watchdog model**: a `tend`/`tend go auto`
mode that ran as an OS-level launchd heartbeat, drained an `.orchestrate/inbox/` drop-zone, and
dispatched queued tasks unattended, plus a `monitor/` web dashboard. That entire apparatus — the
`.orchestrate/bin/*.sh` helper scripts, the `monitor/` dashboard app, the Tend Mode (T-0–T-6) and
Inbox Mode sections that documented it, and the Heartbeat Setup instructions — was **removed from
this skill's source on 2026-08-09**, not merely left dormant. It was archived in every project
that had deployed it on 2026-08-06 (`ORCHESTRATION-REDESIGN-COMPLETE.md` — Claude Code CLI can't
run non-interactively, so a launchd-triggered session hangs waiting for a "go" prompt no one can
answer), and a follow-up investigation found **zero projects anywhere with a live deployment, zero
non-empty inbox drop-zones, and zero orchestrate-related launchd jobs system-wide** — the async
model had no consumers left to justify keeping. See `Core/Task-Orchestrate Async Infra Fully
Removed, Not Just Dormant` in the wiki for the full decision record.

**Everything here is git history, not gone.** `git log -- skills/task-orchestrate/bin/
skills/task-orchestrate/monitor/` finds it if a future project needs the async model restored.

**Current model — manual, synchronous, always:** plan a task (any non-empty input below), review
the plan, say "go" or "go auto", and it runs immediately in that same session — no queue, no
watchdog, no background dispatch. Completion's §6b-direct and §6d are the direct, self-contained
mechanisms that replaced what the removed async infrastructure used to defer to a later cycle.

---

## Invocation Modes

Detect which mode applies from the input:

| Input | Mode |
|-------|------|
| `resume` alone | Resume — list active tasks and wait for user pick |
| Any other non-empty string | New task — plan and execute |
| Empty / no input | If project.md exists: show registry status. Else: ask for task. |

---

## Project Structure

All state lives under `.orchestrate/` in the **current working directory**. Create this layout on first use in any project:

```
.orchestrate/
  project.md          # control plane: shared context + task registry
  tasks/              # per-task phase files (one per active task)
  logs/                # phase logs, verify logs (per-task, written during Execution Loop)
```

### project.md

```markdown
# Orchestrate — {project name or cwd basename}
last_updated: <ISO>

## Shared Context
<!-- Durable project knowledge carried across tasks.
     Append discoveries here at task completion.
     Every new task reads this before planning. -->

## Task Registry
| ID | summary | mode | current_phase | status | last_activity |
|----|---------|------|---------------|--------|---------------|
```

Status values: `pending` · `running` · `awaiting_go` · `awaiting_critic` · `complete` · `failed` · `needs_human`

**Cancelled vs failed:** The registry enum has no `cancelled` value (NF==8 DOMAIN unchanged). A human cancelling a gated (`awaiting_go`) task sets registry status **`failed`** but also stamps durable **`cancelled_at:`** + **`cancel_reason:`** markers into `.orchestrate/tasks/{ID}.md` (mirrors the `bypassed_at:` pattern) — this distinguishes a deliberate cancellation from a genuine **`failed`** row (no marker → review required) when reading the registry later.

### Per-task file — `.orchestrate/tasks/{ID}.md`

Same schema as the former `.task-orchestrate-state-{ID}.md`. The `id`, `task`, `complexity`, `mode`, `total_phases`, `phases` block and OPERATING RULES are identical — only the file location changes.

---

## Permission Check

Read `.claude/settings.json` (project) and `~/.claude/settings.json` (global). Check `permissions.allow` for: `Bash(mv:*)`, `Bash(rm:*)`, `Bash(git push:*)`.

**All present:** proceed silently.

**Any missing:** surface once before presenting the plan:
```
⚠ Auto mode may be interrupted — missing permissions: <list>
Type "grant" · "grant global" · "skip"
```
On "grant"/"grant global": merge missing entries into settings, confirm `✓ Permissions updated`.

**Cross-reference:** the Gate Tier section's Priority 1 destructive-override list (`git push`, bare `mv`, bare `rm`, `rm -rf`, mutating `kubectl`/`helm`, etc.) reuses this exact permission set — see **Gate Tier** below. Do not maintain a second copy of that list.

---

## State File & Resume

**New task:** Generate ID `YYYYMMDD-HHMMSS`. Create `.orchestrate/tasks/{ID}.md`. Ensure `.orchestrate/project.md` exists (create with template if not). Register row in project.md registry.

**Hand-minting a suffix ID mid-cycle** (e.g. a follow-up task registered while another is still in flight): use `openssl rand -hex 2` (or read `/dev/urandom` directly), never bare `$RANDOM` — collision-prone, especially when minting more than one ID in the same shell invocation. Immediately `grep` the live registry for the freshly minted ID before trusting it's unique.

**Resume:** Scan `.orchestrate/tasks/` for active task files.
- None found → ask "What task would you like to orchestrate?"
- One or more found → list `[ID] <task> — phase X/Y (<status>)`. Files with `mode: pending` older than 7 days are abandoned — list separately, offer to delete.
- **Always wait for user to pick an ID** — never auto-load.
- On resume: restore `mode`. If the registry status is `awaiting_go` or `pending`, or there is no `manifest_approved:` and no phase is past `pending`, re-present the plan and wait for "go": a written `mode: auto` is not a go. If `manifest_approved:` is set (mode `gated` or `auto`), continue without a new go: the go was already given. A task that already ran (status `running`, `awaiting_critic` or `needs_human`, so some phase is past `pending`) with no `manifest_approved:` counts the old go and an empty manifest. The Session Budget yield therefore costs one resume, never a question. Read the tail of `.orchestrate/logs/{ID}-learned.md` (the Learning Ledger) and the `## Plan changes` section before choosing the next phase, so nothing learned in the earlier session is lost; also re-check each `parked` phase's `to_clear:` (see Step C ❌ branch). A `needs_human` task whose end review is still unanswered re-presents that review (see **Review at the End**) instead of running anything new.
- `awaiting_critic` on resume: check `captured_output`. If present: skip pre-critic write, go directly to inline assessment. If absent: reset to `pending`, increment retries, re-invoke.

**`resume` must be the full input.** Any other input is a new task.

Resume is now the **expected steady-state** for any task long enough to hit the Session
Budget above, not just a crash-recovery path — see Session Budget & Proactive Checkpoint,
below.

---

## Phase Classification

Classify task complexity: **Lightweight** (2–3) · **Moderate** (4–5) · **Complex** (6). Merge consecutive same-type phases; cap at 6.

### Step 1 — Phase type

| Keywords | Type |
|---|---|
| research, analyze, plan, design, document | instructional |
| implement, build, write code, fix, create, test, verify | execution |
| review, architect, assess, evaluate | reasoning |
| fetch, lookup, list, run, query, git | simple |

Precedence: reasoning > execution > simple > instructional.

### Step 2 — Executor

| Condition | Executor | Model Tier |
|---|---|---|
| simple or instructional phase | **inline** | — |
| execution — narrow (≤2 files, clear spec, ≤5 tool calls) | **inline** | — |
| skill phase where skill declares `inline: true` | **inline · /skill-name** | — |
| research / investigation / challenging analysis (keywords: `investigate`, `research`, `plan`, `design`, `analyze`, `discovery`, `derive`, `INV`, `PLAN`) | **agent/premium** | **Sonnet or higher** |
| execution — moderate or broad (3+ files, iterative), design choices left to the agent | **agent/`executor`** | **Sonnet** (the role's own pin) |
| execution — fully specified and mechanical (renames, bulk edits from an explicit spec, tests that follow an existing convention) | **agent/`mech-executor`** | **Sonnet** (the role's own pin) |
| reasoning phase | **agent/premium** | **Sonnet or higher** |
| any phase that must run in parallel | **agent/*** | *match primary phase tier* |
| skill phase without `inline: true` | **agent/** at tier | *per condition above* |

**Model Tier Specifics:**
- **Sonnet:** Default for investigation, planning, reasoning phases; also for moderate/broad execution that iterates
- **Role agents (execution phases only):** `executor` and `mech-executor` are pinned to Sonnet, so they meet the Sonnet-or-higher rule with no `model` parameter. Do not send research, investigation, plan, design or discovery phases to `scout` or `Explore` (pinned to Haiku): keep `general-purpose` with `model: "sonnet"` for those. The Opus roles were measured on 2 runs per arm and matched the generic agent on quality: `security-reviewer` used about half the tokens (cost 0.9x at 1.33 USD per million Opus tokens, 2.6x at 4.00), `verifier` and `security-executor` cost 1.5x to 1.7x. Use an Opus role only when a plan names it, or when the independent-verifier gate in the Critic section requires `verifier`; `plan-verifier` was not measured.
- **Haiku:** Use for simple, instructional, and narrow execution phases (cost optimization)
- **Opus:** Consider for particularly complex multi-step reasoning; optional upgrade on retry
- **Claude Code:** Specify `model: "sonnet"` (or `model: "opus"`) in Agent() calls; will degrade to Haiku if Sonnet unavailable
- **Cursor:** Before running phases marked for premium tier, switch Cursor to Sonnet in Settings (⌘ + Shift + J)

### Step 3 — Derive per phase

- `depends_on`: phase numbers that must complete first
- `acceptance_criteria`: 2–3 done-statements for execution/reasoning phases
- `gate_tier`: `light` | `moderate` | `heavy` — computed per the **Gate Tier** section below; `heavy` marks a Priority-1 match or the matrix's heavy cell; the **pre-run manifest check** does the parking (a Priority-1 or owner-gate-category action not in the plan's `## Manifest`), whatever the tier

---

## Gate Tier

Every execution/reasoning phase gets a `gate_tier` — `light`, `moderate`, or `heavy` — computed once at Phase Classification Step 3. `heavy` marks a Priority-1 match or the matrix's heavy cell. The pre-run manifest check (see **Execution Loop**) does the parking regardless of tier; the plan's `## Manifest` (see **Plan Presentation**) decides whether a Priority-1 action still needs approval. Priority 2 only adds the moderate audit note. Evaluate in this priority order; **first match wins**:

**Priority 1 — Destructive-override (always `heavy`, no exceptions).** If any action in this phase's declared scope includes:
- `git push` (any form)
- `kubectl scale|patch|rollout|apply` without `--dry-run`
- any mutating `helm` command
- `rm -rf`
- bare `mv` (any invocation — not only `mv -f`)
- bare `rm` (any invocation — not only `rm -rf`)
- credential/secret rotation
- a file write outside the project root (the **project root** is the directory whose `.orchestrate/` holds the task file). A write to a path the phase names as its declared output (`outputs:` or Description in the plan as approved at the go) is covered by the go and is not parked; any other outside write needs a manifest line.

→ `gate_tier: heavy`. This is the same permission set the **Permission Check** section above already tracks (`Bash(mv:*)`, `Bash(rm:*)`, `Bash(git push:*)`) — Permission Check governs whether the action is *allowed at all*; this list governs whether an otherwise-permitted action still needs a human look, and the Manifest decides whether that look is already given (an action named in the approved `## Manifest` runs; one outside it is parked before it runs). Don't maintain the list twice — this is the canonical copy.

**Priority 2 — Feeds an approval gate (at least `moderate`, never downgraded).** A phase "feeds an approval gate" when any of:
- (a) it is a Plan/Challenge-type phase — its output is inherently approval-input (e.g. a `[/skill-name]` phase that produces a plan a later "go" gate consumes)
- (b) a later phase's acceptance criteria explicitly reference this phase's output as a decision input
- (c) the phase block is annotated `approval_feeds: true`

If Priority 4's matrix would land on `light`, bump to `moderate`. If the matrix lands on `heavy`, leave it `heavy`.

**Priority 3 — Unconditional-simple, capped.** Phase type (Step 1 above) is `simple` or `instructional` **AND** `files_changed ≤ 2` → `gate_tier: light` unconditionally. The `≤ 2` cap exists so a bulk simple-typed phase (e.g. a `simple` phase that touches many files) can't ride its *type* to `light` — beyond 2 files it falls through to the matrix (Priority 4) like any other phase.

**Priority 4 — Matrix (default).** Everything not resolved above reads `gate_tier` off this hand-tuned table by (file-count axis, line-count axis). Estimate `files_changed` and total added+removed lines from the phase's declared scope/output.

| Files \ Lines changed | ≤40 | 41–250 | >250 |
|---|---|---|---|
| 1–2 | light | light | moderate |
| 3–5 | light | moderate | moderate |
| 6+ | moderate | moderate | heavy |

**Reading the matrix:** hand-tuned to be monotonic in both dimensions — **not** a literal `max(file-tier, line-tier)` function. Read the cell, don't compute it. Examples: `[1–2 files × ≤40 lines]` = light; `[1–2 files × >250 lines]` = moderate, **not** heavy; `[6+ files × any lines]` = moderate or heavy per the table, never light.

**What gate_tier controls** (applied in Step C below):

| gate_tier | gated mode | auto mode |
|---|---|---|
| light | proceed immediately, no pause | proceed immediately, no pause |
| moderate | proceed, append `⚠ audit note` to the phase log (behaves as `light`) | proceed, append `⚠ audit note` to the phase log |
| heavy (Priority-1 action), action in the `## Manifest` | proceed, no pause | proceed, no pause |
| heavy (Priority-1 action), action NOT in the `## Manifest` | park the phase, reviewed once at the end (never self-approved) | park the phase, same as gated |

"Heavy, in or not in the manifest" applies only to a Priority-1 match: a manifest lists only actions. A phase that is `heavy` by the matrix alone (6+ files and >250 lines) with no Priority-1 action has nothing to list, so it behaves as `moderate` (audit note, no pause).

A Priority-1 or owner-gate-category action outside the manifest is parked in either mode and is NEVER self-approved — see the pre-run manifest check in the **Execution Loop** and the Auto Mode Loop's exception below. It is an `[owner-gate]`: the phase is parked before it runs with `needs: owner approval of <action>` (see Step C ❌ branch), independent phases keep running, dependents wait, the run goes on to the end, and the owner is asked once in the end review (see **Review at the End**; AskUserQuestion, the question starting `[owner-gate]`). The owner-gate categories (go, delete or overwrite, push/publish/share, money, privacy, a template `[human]` step, a decision the owner said they want to make, a spec update the owner wants to decide) always gate when not in the manifest. **Overwrite** means replacing or deleting an existing file that is not a declared output of the phase and was not created by this task; editing the files the phase declares in the plan as approved at the go (its outputs/`files_changed`) is not an overwrite. The spec question is asked once at plan time and listed as a manifest line (see **Plan Presentation**).

---

## Plan Presentation

Read `## Shared Context` from `project.md` before planning — it contains durable decisions and constraints from prior tasks. Incorporate relevant context into the plan (phase design, executor choices, acceptance criteria).

Immediately after reading Shared Context and before drafting the plan, pull a bounded slice of cross-project wiki knowledge: invoke `/wiki-context-pack "<task title/goal>" --budget 1500` once per task (not re-fetched per phase), and write the result verbatim into the task file under a new `## Wiki Context` section so later phases can reuse it without re-querying. Skip this pull entirely when the task's title/Goal matches a wiki-related job (`wiki-*`, `*-wiki-ingest`, `daily-wiki-digest`, or any ticket whose Design section is itself about wiki maintenance) — avoids recursive/wasteful calls. If `wiki-context-pack` errors, returns empty, or the vault isn't configured, degrade gracefully: proceed with planning unchanged and write `## Wiki Context\n(unavailable — proceeded without it)`.

**Mandatory execution phases:** Phases 1 through N-1 are execution work. Phase N is always `Test & Verify` `[inline · execution]` with acceptance criteria: (1) all output files declared in prior phases exist on disk, (2) detected test suite passes or "no test runner detected", (3) when the task's ACs or summary name a project-local smoke script, run it (see Project-local smoke scripts). Omit only for tasks that produce zero file changes (pure queries, documentation with no outputs).

**Mandatory Completion phase (Phase N+1):** Every task MUST include Phase N+1: `Completion [inline · ceremony]` with checklist acceptance criteria:
- [ ] §6b-direct review complete (verdict: PASS | PARTIAL | FAIL)
- [ ] §6d wiki ingestion (page: ___ | not persisted: reason)
- [ ] Shared Context updated (or "n/a — no new findings")
- [ ] Improvement Suggestions filed (or "none: reason")

This is not negotiable. No task is truly complete without Completion. Phase N+1 is where these mandatory post-execution steps are documented and verified. Do not archive, do not mark registry `complete`, do not move to the next task until all four checkboxes are checked and nothing is parked (Completion runs for the finished work even when a parked phase remains; see **Review at the End**).

**Reconcile-and-document literal/numeric ACs:** when a ticket's hard count/literal AC (e.g. `ls web/*.html | wc -l == 11`) conflicts with verified project reality (the real value is 10), do NOT fail the phase or silently pass on the asserted number. Instead reconcile-and-document: run the check, record the *actual* value with evidence in `test_evidence`/verify.log, treat the AC as met at the corrected value, and note the off-by-one (the ticket's total was a guessed/remembered count, not an enumerated sum). This is an evidence correction at verification, not a replan, and a replan may not do it.

```
TASK PLAN — `<summary>`  Complexity: Lightweight|Moderate|Complex (N execution phases + Completion)
Phase 1: `<name>` [inline · simple] → `<output>`
Phase 2: `<name>` [inline · execution] → `<output>`
Phase 3: `<name>` [/skill-name · agent/Sonnet] [parallel with 4] [gate_tier:moderate] → `<output>`
Phase N-1: `<name>` [agent/premium] → `<output>`   ← research/investigation
Phase N: `Test & Verify` [inline · execution] → `verify.log`   ← execution final
Phase N+1: `Completion` [inline · ceremony] → (see template below)   ← MANDATORY POST-EXECUTION
```

`[gate_tier:...]` is optional in the phase line — surface it when it's `moderate` or `heavy` (worth flagging to the human up front); omit for `light` phases to keep the plan readable. Every Priority-1 action must also appear in `## Manifest` below, or its phase is parked.

**Completion phase template (always Phase N+1):**
```markdown
### Phase N+1: Completion [inline · ceremony]
status: pending
- [ ] §6b-direct review complete (verdict: PASS | PARTIAL | FAIL)
- [ ] §6d wiki ingestion (page: ___ | not persisted: reason)
- [ ] Shared Context updated (or "n/a — no new findings")
- [ ] Improvement Suggestions filed (or "none: reason")
```

**Questions before the go — decide, don't ask.** Sort every open question before presenting the plan. A **non-critical** question (the conversation, task file, specs, `logs/owner-answers.jsonl`, memory, wiki or code answers it, or a safe default exists) is decided by you and written into the plan as `decided: X (source: Y)`; the owner can overrule it at the go. Only a **critical** question — only the owner can decide it, or a wrong guess is costly or hard to undo, or the answers lead to very different work — is asked, one at a time (use the `ask-one-by-one` skill), before the go. After the go no routine question is asked; a critical question that arises after the go is a blocker: park the phase with `needs: owner decision on <x>`. A question the Learning Ledger or the owner-answers log already answers is not asked again.

**`## Manifest` (mandatory section of the plan).** List every gated action the run expects, so one "go" can approve them all: `git push` of a named branch, named downloads, ports, a spend cap, deletes or overwrites by exact path (overwrite as defined in **Gate Tier**: an existing file that is not a declared output and not created by this task), every other Priority-1 action by exact command or path, and spec updates (yes/no, naming the spec file). Ask the spec question once at plan time (recommended default: update the spec first), then list the result as a manifest line. For any spec-update step the go is the yes: the update skill's own once-question (for example `sdd-update-specs`) is skipped because the manifest line covers it, and the recorded yes is the go. The manifest may name a path pattern for task-created scratch files (for example the task's scratch folder under `tmp/` and its `.bak` backups); a pattern entry covers `rm`/`mv` inside it. Write `none` if there are none. The one "go"/"go auto" approves the plan AND the manifest (same pattern as `mcp_preauthorized`). An action inside the manifest never pauses; one outside it is an `[owner-gate]` (see **Gate Tier**). A plan with no `## Manifest` section (for example a task-breakdown plan) is treated as an empty manifest: every Priority-1 or owner-gate-category action in it is outside the manifest.

Present the plan with the decided lines, the manifest and any critical questions:
```
▶ Decided (overrule by saying so): <decided: X (source: Y) lines — omit if none>

📋 Manifest (approved by "go"): <the ## Manifest items, or "none">

❓ Critical questions (only the owner can decide):   ← omit if none; ask one at a time
1. <question>

⚠ MCP services involved: <list>   ← omit if none

Answer inline, then: "go" (gated) · "go auto" (ungated) · describe changes · "abort"
```

If there are no critical questions and no MCP: `▶ Plan looks clear — type "go" or "go auto" to proceed.`

Write task file to `.orchestrate/tasks/{ID}.md`. Register row in `project.md` with `status: awaiting_go`.

---

## On "go" / "go auto"

Update task file `mode` immediately:
- `"go"` → `mode: gated`
- `"go auto"` → `mode: auto`
- `"go auto, approve MCP: <list>"` → `mode: auto`, `mcp_preauthorized: [<list>]`
- Free-form → treat as plan revision, re-present.

An explicit "go" or "go auto" is still required before any execution — and it approves the plan AND its `## Manifest`. Nothing else ("resume", "continue", silence) is a go. Record the manifest as approved in the task file (`manifest_approved: <date>`); an edit to the manifest after the go (including a replan that would add an action) needs a new go for the added item. Create the task's empty Learning Ledger (`.orchestrate/logs/{ID}-learned.md`, see **Learning Ledger & Replan**) together with the task-file stub, and initialise `replans: 0`, `fix_phases: 0` and `manifest_approved: <date>` in that stub.

**What `go` and `go auto` still differ in.** The two loops are the same (see Auto Mode Loop and Gated Mode Loop): both approve the plan and its manifest, both park an out-of-manifest action, both run Completion. They differ only in `mode:` and what follows from it: `go` (gated) keeps the explicit "go" as the approval and runs the ready phases one at a time; `go auto` records `mode: auto`, launches independent ready phases in parallel, and accepts MCP pre-approval (`go auto, approve MCP: <list>` writes `mcp_preauthorized:`). Neither mode asks in the middle of a run: an MCP phase not covered by `mcp_preauthorized` or a manifest line is parked (see **MCP Gates**).

**What asks or stops in the middle of a run — the only things:** the explicit go (a resume re-presents an unapproved plan), the critical questions asked before the go, the Permission Check (a denied registry `Edit` follows the same stop-and-ask rule), and the Session Budget yield (a resume, never a question). Nothing else asks or stops. A step text (for example a template `do:` line, or a template `human` step, a phase marked `owner gate`) that says "ask" does not override this: decide a non-critical question as a `decided:` line, and park the phase when only the owner can decide it. Everything that needs the owner is judged conservatively through the run and reviewed once at the end (see **Review at the End**).

**Cross-task `depends_on:` gate:** if the task file declares a `depends_on:` on another task's registry ID, read that row from `project.md` directly before proceeding — if it isn't `complete`, do **not** update this row to `running`; report back which task (`<dep_id>`, its status) is blocking and stop. Otherwise proceed.

Update project.md registry row: `status: running`.

**Immediately after this write — before any phase research/work:** write `.orchestrate/tasks/{ID}.md` (a stub is fine: header + phase list from the plan, phases `pending`). Do not defer this until Phase 1's Step A capture. Since another interactive session could concurrently be working the same project (see the Pre-execution duplicate-completion guard below), writing the stub promptly is what lets a concurrent session recognize this task is already claimed rather than duplicating it.

---

## Execution Loop

**Self-refresh at start of each turn:** re-read this skill file and the task file. Skip only if this is the first turn after Skill tool was just invoked.

**Pre-execution duplicate-completion guard:** before selecting/running the next phase for this ID, do a cheap check for whether `orchestrate-history/` already contains an archive for it — this matters because execution is interactive, not exclusive: another concurrent session (a second terminal, another human) can legitimately be working the same project at the same time.
```bash
ls .orchestrate/../orchestrate-history/*-"{ID}"-*.md 2>/dev/null   # or: grep -l "{ID}" orchestrate-history/*.md 2>/dev/null
```
- **No hit:** proceed normally — this is the common case; the check costs one `ls`/`grep`.
- **Hit:** this ID is already done — a concurrent session, or (rarer) this same session's own prior work, already completed and archived it. Do **not** run (or continue) the phase loop for it. Skip straight to the Completion sequence's reconcile behavior: confirm the registry row reflects `complete` (flip it if it still shows `running`), confirm a MANIFEST line exists for the archive (do not create a duplicate), then move on to the next task.
- **Why this catches more than a once-at-claim check:** `Self-refresh at start of each turn` above already re-enters this section once per phase/turn, so this guard naturally re-fires at every phase boundary for a multi-phase task, not just once before Phase 1 — a concurrent session's completion landing mid-task is caught at the next phase boundary rather than only at this session's own Completion step.

**Ready phases** = all `depends_on` entries are `✓ complete` AND status is `pending` AND no `parked_at:`.

**Pre-run manifest check (before dispatching or running every ready phase).** Read the phase's declared scope. If it contains a Priority-1 action (see **Gate Tier**) or an action in the owner-gate categories of **Gate Tier** that is not in the approved `## Manifest`, PARK the phase without running it: `parked_at:`, `needs: owner approval of <action>`, `why:`, `to_clear: owner adds the action to the manifest` (the `approve` answer in the end review, `⏸ retry · skip · replan · abort · instruct · approve`, adds it and the phase is then retried). It is never self-approved. Independent phases keep running; dependents wait. A `moderate` phase, or a matrix-`heavy` phase with no Priority-1 action, is not parked: run it and write the `⚠ audit note` in Step C. An action in the manifest runs, but a live `kubectl`/`helm` mutation stays under the project CLAUDE.md review-script rule even when the manifest lists it. A conditional manifest item keeps its condition: it runs only when its condition holds. A template `human` step (a phase marked `owner gate`) is not manifest-checked: it is parked by its own definition (`needs: owner answer to its review: question`, `why: template human step`, `to_clear: owner answers in the end review`), and the end review asks its question.
The Auto-Resolution Check (below) applies to failures, not to a park caused by a missing manifest approval: a cross-project write outside the manifest is parked for approval even though the classifier would say "attempt it".

### Inline phase execution

**Verify a ticket's stated causal narrative before acting on it:** if a task's Goal/Context asserts a specific causal claim about why something is in its current state — especially "X was deliberately done/removed by completed task `<ID>`" or "Y is redundant because of Z precedence" — spot-check that claim against the referenced task's actual archive (`orchestrate-history/`, or its live `.orchestrate/tasks/{ID}.md` if still present) before treating it as ground truth for planning the fix. A ticket can cite specific, real task IDs and still be wrong about what those tasks actually did — e.g. citing a task as having "completed" a removal when its archived phase shows `✗ failed (blocked — ...)`/bypassed and never executed. Acting on an unverified narrative can compound the original error (e.g. permanently removing something that was never actually superseded) instead of fixing it. Found on task `20260729-inbox-F5CA`: a ticket blamed a missing permissions-config entry on a "completed" PERM-CHMOD-IMPL/VERIFY chain that, per its own archive, had been bypassed without ever running.

**Re-verify a ticket's cited symptom/repro before acting on it, too:** the same skepticism applies when a ticket justifies a fix with a live repro instead of a causal narrative — e.g. "confirmed live: `<repro command>` fails with `<symptom>`". That note was true when the task was planned, but another same-day task can land a fix for the exact same symptom before this one is picked up, making the cited output stale by execution time. Before applying the described fix, re-run the cited repro/symptom command live and confirm it still reproduces — do not assume a "confirmed live" note in the ticket body is still true at dispatch time. If it no longer reproduces, treat the ticket as already resolved (verify, don't blindly apply the fix) rather than reapplying a now-unnecessary change. Found on task `20260731-inbox-6D13`: the ticket cited `test-requeue-unblocked.sh` FATALing as live justification, but an earlier same-day task (`D4D1`, commit `8ecd8af`) had already fixed it before 6D13 was dispatched; re-running the repro live (instead of trusting the ticket's cited output) showed it already passing, so 6D13 correctly made no changes.

**human_resolution:** Before running (or retrying) a phase, check the phase block in the task file for a `human_resolution:` line. If present, prepend this to your context for the phase:
> "Human resolved this block with: `<text>`. Proceed using this answer."
After the phase completes `✓ complete`, strip the `human_resolution:` line from the task file (rewrite the phase block without that line). The owner's answer is also recorded as a `decision` entry in the Learning Ledger (see **Learning Ledger & Replan**, with its evidence pointer) when the answer is given, so it outlives the strip.

**Ledger read (every phase start):** read the entries of `.orchestrate/logs/{ID}-learned.md` whose `affects:` names this phase, plus every `scope: project` entry (see **Learning Ledger & Replan**).

Run the phase directly with your own tools. When done, produce:

```
## PHASE OUTPUT
files_changed: [list or "none"]
summary: <one sentence>
confidence: high | medium | low
blockers: [list or "none"]
acceptance_criteria_met: [✓ criterion 1 | ✗ criterion 2] or "n/a (simple/instructional)"
test_evidence: <commands actually run to verify behavior, e.g. "7/7 dry-run pass; make test ALL SUITES PASSED; launchctl list: LastExitStatus=0"> or "n/a (no code changes)"
```

Evaluate against acceptance criteria inline. Assign: **PASS** · **PARTIAL: \<gap\>** · **FAIL: \<reason\>**.

**AC gate:** any `✗` in `acceptance_criteria_met` classifies the phase as PARTIAL or FAIL — never PASS, regardless of confidence.

If `files_changed` non-empty: run Bash lint/build/test. Downgrade to PARTIAL if fails.

**Top-level files_changed (mandatory when non-empty):** If this phase's `files_changed` is non-empty, append/update a top-level `files_changed: <paths>` line in the task file itself (union across all phases run so far — not only inside this phase's `## PHASE OUTPUT` block's `files_changed` field or prose). This mirrors the Agent phase execution instruction below — Completion's §6b-direct independent review and §6d's wiki-persistence decision both need this top-level line to classify the change without re-deriving it from every phase log; omitting it risks a real code change silently reading as "no code changes" at Completion time.

**External-repo commit hygiene (inline or Agent-dispatched phases alike):** Before editing any file outside this project's own root (e.g. a fix applied under a different repo in `~/apps/`), run `git -C <target-repo-root> status --short -- <file>` FIRST, before making the edit. If that pre-edit check already shows an uncommitted diff on that file **not authored by this phase**, do not silently layer a new edit on top of it — flag the pre-existing backlog in `test_evidence`/`blockers` (name the file and note a prior uncommitted diff exists) so it surfaces at the moment it's found, rather than compounding until a dedicated audit catches it later. After making the change, run `git -C <target-repo-root> status --short -- <file>` again, then either commit locally in that repo with a descriptive message (`git -C <target-repo-root> commit -m "<message>"` — local commit only, never `git push` without explicit approval) or record in `test_evidence` exactly why it was left uncommitted (e.g. "batching with an in-flight follow-up", "awaiting human review before commit"). Without this, a real fix can sit uncommitted indefinitely with no signal from the task file that it's incomplete from a repo-hygiene standpoint — a linecook fix sat uncommitted across 4 completed registry rows before a later task finally committed it (task 20260729-inbox-6B23/DDF6), and 4 more `ai-toolbox/skills/*/SKILL.md` files independently accumulated the identical uncommitted, multi-ticket backlog before a dedicated audit found them (task 20260730-inbox-16C8).

**Fork-hook verification (inline or Agent-dispatched phases alike, non-skippable when applicable):** If this phase spawns a fork (`Agent({subagent_type: "fork", ...})`) whose directive includes a tool call a `PreToolUse` hook may intercept (a live-mutating `kubectl`/`helm` command, a write outside the project root, or any other hook-gated action), do not accept the fork's own self-report as confirmation of what the hook did. Fork self-reports for hook-gated tool calls have been independently proven unreliable in three concrete ways — vague, completely empty, or outright false (task `20260830-140000` Phase 15; `reports/hooks/test_run.md`) — so a phase that trusts one uncritically can mark a denied or queued action `✓ complete` on the strength of a fabricated or absent claim. Instead, verify via `ForkHookVerifier` (`scripts/fork-hook-verifier.ts`, packaged in task `20260903-020955`): call `verifyBlockingHook`/`verifyTranscript` against the fork's raw transcript at its `output_file`, and `verifyIndependentSideEffect` against any filesystem side effect the hook itself wrote (e.g. a `.orchestrate/kube-reviews/pending/*.json` queue file), and cite the returned `evidence` array — not the fork's prose — in `test_evidence`. Note the `ts-pretooluse`-style inversion: for an advisory hook whose non-firing inside a fork is the expected behavior, `verified: true` means "confirmed absent," not "hook fired" — see `reports/hooks/fork_template.md` §9 before writing the check.

**Phase log write (mandatory — atomic, single call):** Append the full PHASE OUTPUT block to `.orchestrate/logs/{ID}-phase{N}.log` in ONE call — write the header and body together, never as two separate writes:
```bash
cat >> ".orchestrate/logs/{ID}-phase{N}.log" << 'EOF'
=== Phase N (retry R) — <name> <ISO> ===
<full PHASE OUTPUT block>
EOF
```
The log name follows the phase's `result_log:` pointer, not its current number: renumbering never renames a log, and a fix or inserted phase uses a fresh name `{ID}-phase{N}-fix{n}.log` or `{ID}-phase{N}-new{n}.log`. Include `(retry R)` in the header only when `R > 0` — check the phase's own retry count before writing, don't hard-code it. If the PHASE OUTPUT block is missing (raw-text fallback), still write the body, prefixed with `[no PHASE OUTPUT block — raw agent text below]`, rather than dropping it. **Never write the header via a separate call "to mark progress" and come back for the body later** — a header-only log with no body is worse than no log at all, since it looks like the phase ran but recorded nothing.

**State write is mandatory after every inline phase** — follow Steps A/B/C immediately. Never defer or batch.

**Inline skill invocation:** For `[inline · /skill-name]` phases, read the skill's SKILL.md, follow its instructions directly. Announce `▶ Phase N — <name> (inline)`.

### Agent phase execution

Announce `▶ Phase N — <name>`.

**Model tier selection:** Refer to the Phase Classification table above (Step 2 — Executor). If the phase keywords match "research / investigation / challenging analysis / reasoning", dispatch at **Sonnet** tier:

```javascript
Agent({
  description: "Investigation phase — determine approach",
  prompt: "Research the options and write a plan...",
  model: "sonnet",  // Premium tier for investigation phases
  run_in_background: false
})
```

For a role row of Step 2 (`agent/executor`, `agent/mech-executor`, or an Opus role a plan names), pass the role and no model, so the role's own pin applies (`executor` and `mech-executor` pin Sonnet):

```javascript
Agent({ description: "Implement phase N", prompt: "...", subagent_type: "executor", run_in_background: false })
```

For narrow execution phases (≤2 files, clear spec), use standard tier (Haiku or unspecified). The model parameter takes precedence over any `@claude/*/SKILL.md` frontmatter, so always specify explicitly when a phase tier differs from the skill's default.

**Agent prompt must include:**
1. **Prior phase result paths**, never pasted text — the `result_log:` path of each `depends_on` entry, plus the Learning Ledger path `.orchestrate/logs/{ID}-learned.md` (the agent reads only the entries whose `affects:` names its phase and the `scope: project` ones; never paste ledger text into the prompt). The dispatched agent reads these itself, on its own fresh budget, only if it actually needs a dependency's detail. This keeps prompt size O(1) regardless of how many phases already ran — a phase 40 dependency chain means a fixed list of paths, not 39 phases of pasted summaries.
2. Absolute working directory
3. `## Shared Context` from project.md (paste verbatim — gives agent project-level knowledge)
4. Acceptance criteria: "This phase is complete when: 1. … 2. … 3. …"
5. Required output: `## PHASE OUTPUT` block with files_changed / summary / confidence / blockers / acceptance_criteria_met / test_evidence
6. If skill embedded: paste SKILL.md body directly — do NOT invoke Skill tool from within agent
7. The manifest path (the approved `## Manifest` in the task file); an action outside it goes in `blockers`, not executed; a blocker that names an out-of-manifest action is parked with `needs: owner approval of <action>` (the classifier's C6 does not apply to it), and an inline phase stops before doing it
8. Instruction: also write a top-level `files_changed: <paths>` line into the task file itself (not only inside the per-phase `## PHASE OUTPUT` block's `files_changed` field or prose) — Completion's §6b-direct and §6d both grep the task file for `^files_changed:` to classify the change; a top-level line lets them do that without re-deriving it from every phase log

**Parallel phases:** launch as multiple Agent calls in one message (max 6). Wait for all before assessing.

**Foreground vs background:** default foreground. Use `run_in_background: true` only when > 5 min expected AND there is independent work to run concurrently.

After agent returns: extract `## PHASE OUTPUT`. If missing → treat as ⚠️ with gap "no PHASE OUTPUT block".

**Usage record (mandatory for agent phases):** the agent cannot report its own usage; the dispatching session sees it in the Agent result (`total_tokens`, `tool_uses`, `duration_ms`). Write one line directly under the phase log header, in the same atomic call as the PHASE OUTPUT block: `usage: role=<subagent_type, or general-purpose>, model=<the model parameter, or "role pin">, total_tokens=<n>, tool_uses=<n>, duration_ms=<n>`. One line per attempt when a phase retries. An inline phase writes `usage: inline`. If the Agent result shows no usage, write `usage: not shown`; never estimate it.

**Phase log write (mandatory — atomic, single call):** Append the full PHASE OUTPUT block (or the raw agent return text if block is missing) to `.orchestrate/logs/{ID}-phase{N}.log` the same way as inline phases above — one call, header, `usage:` line and body together, `Phase N (retry R)` when R > 0. Never write the header via a separate call "to mark progress" and come back for the body later.

### Critic & micro-verifier (inline; only the independent-verifier gate below dispatches an agent)

An agent's report is a claim, not proof: check its output or side effects (files on disk, command output) before the critic grades it.

For execution and reasoning phases:
- **PASS** — all criteria met AND no `✗` in `acceptance_criteria_met` AND `test_evidence` shows behavioral confirmation (not just file existence)
- **PARTIAL: \<gap\>** — most criteria met but one unmet; OR one or more `✗` in `acceptance_criteria_met`; OR `test_evidence` is absent/weak for an execution phase
- **FAIL: \<reason\>** — key criterion not met or blocker caused by this change

**Rule:** any `✗` in `acceptance_criteria_met` disqualifies PASS — minimum PARTIAL.
**Rule:** for execution phases, `test_evidence: n/a` or missing = PARTIAL unless the phase made zero file changes.
**Rule (external-repo commit hygiene gate — non-skippable):** if any `files_changed` path resolves outside this project's own root, `test_evidence`/`blockers` MUST show the pre-edit `git -C <target-repo-root> status --short -- <file>` check plus either a local commit or an explicit stated reason it's left uncommitted (per the External-repo commit hygiene rule above). Its absence is not a stylistic gap — treat it exactly like a missing `test_evidence` for an execution phase: PARTIAL, not PASS, even if every other criterion is met. This is the gate the prose-only version of the rule lacked, and its absence is what let 4 `ai-toolbox` skill files accumulate uncommitted multi-ticket backlogs undetected (task 20260730-inbox-16C8).
**Rule (fork-hook verification gate — non-skippable):** if this phase spawned a fork whose directive included a hook-gated tool call, `test_evidence` MUST show a `ForkHookVerifier` check (`verifyBlockingHook`/`verifyTranscript`/`verifyIndependentSideEffect`) against the fork's raw transcript and/or independent side effect — not just the fork's own self-report text. Its absence is not a stylistic gap — treat it exactly like a missing `test_evidence` for an execution phase: PARTIAL, not PASS, even if every other criterion is met. A fork's self-report for a hook-gated action has been independently proven vague, empty, or false (task `20260830-140000` Phase 15) — trusting it uncritically is exactly the failure mode `ForkHookVerifier` (task `20260903-020955`) exists to close.
**Rule (independent-verifier gate — high-stakes execution phases):** if an execution phase changes files outside this project's own root, changes shared state (a pushed branch, a database, a cluster, a config other tools read), or produces a figure, report or claim that the task's final output states as a finding for others to rely on, the critic's PASS is not enough. Dispatch a fresh `verifier` (`Agent({subagent_type: "verifier", ...})`, an Opus role, so a different model from the Sonnet executors) with only the diff or paths and the acceptance criteria — not the executor's reasoning or conclusion. The phase is PASS only when it returns CONFIRMED and `test_evidence` cites its findings; REFUTED is FAIL, INCONCLUSIVE is PARTIAL. If the `verifier` role is unavailable in this environment, write that in `blockers` and cap the phase at PARTIAL; never substitute the inline critic's PASS. Routine phases keep the inline critic, so the 1.5x to 1.7x verifier cost applies only here. §6b-direct's end-of-task review still runs; it may cite this verifier's verdict but does not replace it.

If `files_changed` non-empty: run Bash verify (build, lint, fast tests). Override to PARTIAL if fails.

Classify blockers: `pre-existing` or `caused-by-change`. Pre-existing → note only, do not downgrade.

For **simple** and **instructional** phases: apply a lightweight confidence-only gate (no full criteria assessment). If `confidence: low`, downgrade to ⚠️ per the Step B verdict table; high or medium confidence → ✅.

**Regression "teeth" tests — back up before breaking a tracked file, restore from the backup.** When a Test & Verify step must temporarily break a **tracked** source file to prove a regression actually fails (a "does this test have teeth?" check), first back the file up with `cp <file> <file>.bak` (or `git stash` / a `git checkout -- <file>` restore point) and restore it **from that backup** — NEVER reconstruct the file from model context (that risks silent truncation/drift). After restoring, confirm `git diff --stat` for that file is empty.

### Project-local smoke scripts (Test & Verify)

When a task's **Goal**, **Acceptance Criteria**, or registry **summary** names a project-relative script (e.g. `examples/langgraph/smoke_pattern1_drop.py`), the Test & Verify phase MUST run that script from the project root — do not substitute file-existence or read-only checks.

**Detection:** task summary, AC bullets, or phase acceptance criteria mention a path ending in `.py`/`.sh`, or an explicit `python3`/`bash` command.

**Execution:** run from project CWD; record exit code and tail output in `test_evidence` and `.orchestrate/logs/{ID}-verify.log`.

**Examples:**
- Summary "Pattern1 Smoke Test" → `python3 examples/langgraph/smoke_pattern1_drop.py`
- AC "run `bash scripts/foo.sh`" → execute exactly that path relative to project root

---

## Auto-Resolution Check & Human-Only Block Classifier

Writing `status: needs_human` without first attempting self-resolution is a **protocol violation** — a human's attention is the most expensive resource in a manual, synchronous model, more so than in the old async one. Before parking a phase as blocked or setting `status: needs_human` (Step C's ❌ branch below), you MUST:

**1. Check for trivial self-resolution first.** Any of these mean the block is NOT genuinely human-only — attempt the action instead of parking:
- **C1** a creatable missing directory under the project root
- **C2** deferred/out-of-scope AC language already present in the phase block
- **C3** a one-shot retryable transient error (EPIPE/ETIMEDOUT/429-style)
- **C4** a referenced report/doc already shows closure (`**Status:** ✅`, `**Closed:**`)
- **C5** a downstream task this one references is already `complete` in the registry
- **C6** a locally-executable action mislabeled as a block — a cross-project file write, a reversible settings/config write, a script you can just run. "Looked risky" or "cross-project" is not itself a block.

**2. If none of those resolve it, apply the Human-Only Block Classifier.** A task may only be left `needs_human` when it states a **concrete external dependency the agent cannot satisfy itself** — any one of:
- A live cluster/infra op the agent cannot run (a blocked `kubectl apply/exec`, no credentials, no access).
- An external service that must recover on its own (a third-party API outage, an external system in a bad state) — outside the agent's control.
- A missing human decision, credential, or approval the agent has no way to obtain.

**NOT valid blockers — attempt them, never gate on them:** a cross-project or local file write (you can write to any path under `~/apps/`), a reversible settings/config write, a script you can just run. "I didn't try" or "looked risky" are not concrete external dependencies.

**3. Structured ask (genuine blockers only):** to land `needs_human`, the task file must carry `needs:`, `why:`, `to_clear:` naming the concrete external dependency — free-text "BLOCKED ON HUMAN" alone doesn't satisfy this; attempt self-resolution instead.

**4. Retry a prior tool-level rejection once before trusting it.** A genuine Write/Shell "Rejected" event on a cross-project or local path was real for *that* session, but the rejection can be session-scoped rather than a durable restriction — before re-deriving `needs`/`why`/`to_clear` from a task parked for this reason, retry the exact same call once; it may have silently cleared.

**5. Park, don't silently keep re-asking.** Once the classifier confirms a genuine human-only block, write `bypassed_at: <ISO>` + `bypass_reason: <one line>` into the task file — this is a durable marker so a later session (yours or a human's) sees at a glance that this was already evaluated, rather than re-litigating the same block from scratch. The blocked phase itself is PARKED (`parked_at:`, `needs:`, `why:`, `to_clear:` in its phase block); the registry row moves to `needs_human` only when no other phase can run (see the Step C ❌ branch). Clear the markers (a human editing the task file with the resolution) once the block is actually resolved.

**INV/IMPL/VERIFY chain — re-verifying after later human action.** For work that must touch a shared external system (a git push, a live cluster mutation) under a gating convention, splitting it into three tasks — `*-INV` (read-only, writes an exact-commands plan), `*-IMPL` (gated, stages the plan's commands into a script, never runs it), `*-VERIFY` (depends on IMPL, independently checks live state) — still applies in the manual model. `*-VERIFY`'s dependency only tracks IMPL reaching `complete` (script *staged*), not the human actually *running* it later, so VERIFY can correctly report "not yet done" and complete normally before the human runs the staged script. When you later learn the script *has* run: manually re-perform VERIFY's own checks and append a dated `## Re-verification — <ISO>` section to its result doc — don't edit or delete the original "not yet done" section, and don't create a new task for this; append below it so both verdicts stay on record.

---

## Learning Ledger & Replan

A task keeps learning until the end: what a phase finds is written down once, read by the phases it affects, and used to edit the pending part of the plan inside a fixed envelope. Step C below calls this section after the critic passes.

**Learning Ledger.** One append-only file per task, `.orchestrate/logs/{ID}-learned.md`, one line per entry, never edited or deleted:

```
L<n> | phase <k> | fact|decision|constraint|failure | <claim> | evidence: <path:line or command output file> | affects: <phase numbers> | scope: task|project
```

- **Write** at Step C, for ✅ and ⚠️ alike (a ❌ writes its `failure` entry too). Every entry needs an `evidence:` pointer; an agent's self-report alone is not evidence, so an entry without a pointer is not written.
- **Read** at each phase start: only entries whose `affects:` names that phase, plus every `scope: project` entry. Agent prompts get the PATH of the ledger, never pasted text.
- **Owner answers** are recorded as `decision` entries (this generalises the per-phase `human_resolution:`). The evidence is the task-file `decided:` line or `owner-answers.jsonl:<line>`; for a decision made after the go it may be the file:line of the source that answered it. `phase 0` entries are allowed when the ledger is created at the go. A non-critical question after the go is decided by you and recorded as a `decision` entry. A question the ledger or the owner-answers log (`logs/owner-answers.jsonl`) already answers is not asked again in the task.

**Replan checkpoint** (a step of Step C ✅, after the critic passes and the ledger entries are written). Look only at the pending phases that the new entries `affect`, and for each choose: keep, edit, insert or drop. The change is free inside the **ENVELOPE**: the Goal, the Rules and Out of Scope, the approved `## Manifest`, and the final phase's acceptance criteria. A plan without `## Goal`/`## Out of Scope` (not from task-workflow) has the `task:` line, the manifest and the final phase's acceptance criteria as its envelope. `## Plan changes` is created at the first change; resume treats a missing one as empty. ("the final phase" here means the Test & Verify phase; Completion is the one after it). Rules:
- Each change is one line under `## Plan changes` in the task file: what changed, why, and the ledger id.
- **Never lower or remove an acceptance criterion.** Adding or tightening one is allowed.
- **Never drop Test & Verify or Completion.** A dropped phase's acceptance criteria must move to a remaining phase; otherwise the drop is an owner gate.
- **At most 3 replans per task** (a checkpoint that changes the plan counts as one; keep `replans: <n>` in the task file, starting at 0). Each replan beyond the 3rd is an owner gate (see **Owner gate** below).
- A change that would leave the envelope — touch the Goal or Out of Scope, add an action outside the manifest, or lower an acceptance criterion — is not made; it is an owner gate (see **Owner gate** below).
- Adding or changing a phase's `outputs:` or declared files is an envelope exit (an owner gate) unless the path is under the project root and is not an existing file. Only outputs declared in the plan as approved at the go count as covered by the go.
- An inserted phase goes immediately before Test & Verify, and Test & Verify depends on it.
- Inserting or dropping a phase renumbers the later phases and their `depends_on` in the task file only. Renumbering never renames a phase log: each phase keeps its `result_log:` pointer, and a new phase uses a fresh log name (`{ID}-phase{N}-new{n}.log`). The ledger is append-only and is not edited: append ONE `decision` ledger line that maps old to new phase numbers (the old-to-new map goes in that same line); readers translate `affects:` through it and `## Plan changes`. `total_phases` is +1 per insert and -1 per drop.
- A replan that touches 3 or more phases gets a read-only `plan-verifier` pass over the changed pending phases before they run: pass it the unit ID `{ID}-replan-{n}` (n = the replan number), the task-file and ledger paths (see `plan-verifier.md`), never pasted text; the changed phases are the ones listed under `## Plan changes`. A REVISE result means revise the replan once with the findings; a second REVISE is an owner gate (see **Owner gate** below).

**Owner gate (meaning).** Where this skill says "owner gate" (replan cap, envelope exit, second REVISE, fix-phase cap, Rabbit Hole, verification gaps after the cap) it does NOT ask in the middle of the run. Take the conservative choice yourself: the plan stays as it is, the unsafe or extra change is not made, nothing extra is spent (never a Priority-1 or owner-gate-category action). A replan over the cap, out of the envelope or twice sent back by the plan-verifier is not made, and the pending phases run as they are. A phase that cannot go on as it is (Rabbit Hole, fix-phase cap) is parked with `needs: owner decision on <x>`; independent phases run, dependents wait. Write ONE line under `## Review at end` in the task file: `decided: X (source: Y) | why: <reason> | alternative: <what the owner could pick instead>`. The owner sees it once, in the end review (see **Review at the End**).

**Fix-phase rule.** A fix phase starts only after the retry ladder is exhausted for the failing phase. A failed verification counts as exhausted at once (no ladder). A normal phase whose ❌ or ⚠️ ladder is exhausted goes to Rabbit Hole Prevention, not to a fix phase. A failed verification (a `✗` in a Test & Verify phase, or a `✗` line in Job Verification that names phase N) inserts a fix phase, with the failing criterion as its acceptance criterion; the fix phase depends on the phases that criterion needs, and its log is `{ID}-phase{N}-fix{n}.log`. Insert it immediately BEFORE Test & Verify in both cases (a `✗` line in Job Verification that names phase N, or a `✗` in Test & Verify), add it to Test & Verify's `depends_on`, and reset the failed verify phase to `pending` and run it again. `total_phases` is +1 per insert (-1 per drop). Test & Verify stays the last phase before Completion. Completion renumbers and stays last at `total_phases + 1` (the Completion grep `^### Phase [0-9]*: Completion` still finds it). Renumbering follows the replan rule above (task file only, logs keep their names, one `decision` ledger line). A fix phase inherits the declared outputs and manifest coverage of the phases its failing criterion needs; an inserted phase may declare outputs only under the project root and not over an existing file, otherwise it is parked (the envelope-exit rule above). Log each fix phase as a `## Plan changes` line; fix phases are outside the 3-replan count. At most 2 fix phases per task (`fix_phases: <n>`, starting at 0); after that, the owner gate. This replaces the old "Verification found gaps" gate. If a fix phase is inserted after Completion has started, Completion stays last and its checkboxes stay unchecked until the re-run passes.

---

## Feedback → Decision → Execute (Steps A/B/C)

**Step A — Capture:**
```
phase N status → awaiting_critic
phase N captured_output → {summary, confidence, files_changed, blockers, acceptance_criteria_met, test_evidence}
phase N result_log → .orchestrate/logs/{ID}-phase{N}.log
```
Write only the pointer (`result_log:`) into the task state file — the full `## PHASE OUTPUT` text already lives in the phase log (Phase log write, above); never also write a `raw_output:` full-text copy into `.orchestrate/tasks/{ID}.md`. This is what keeps "Self-refresh at start of each turn" (first item of the Execution Loop) bounded and constant-size per turn regardless of phase count — without it, the task file grows by one full raw-text block per phase, the same unbounded-growth failure mode this section's link-based Agent prompts (above) fix on the dispatch side but not on the parent's own re-read. Update project.md registry: `status: awaiting_critic`.

**Step B — Verdict table:**

| Assessment | Confidence | Blockers | Verdict |
|---|---|---|---|
| PASS | high or medium | none | ✅ |
| PASS | low | none | ⚠️ "low confidence" |
| PASS | any | pre-existing only | ✅ with note |
| PASS/PARTIAL | any | caused-by-change | ❌ first blocker |
| PARTIAL | any | any | ⚠️ critic's gap |
| FAIL | any | any | ❌ critic's reason |
| (block missing) | — | — | ⚠️ "no PHASE OUTPUT block" |

Simple/instructional: high/medium confidence → ✅, low → ⚠️.

**Step C — Act:**

- **✅** → write checkpoint (`✓ complete`, copy summary). Reset retries to 0. Then, in order: (1) **append ledger entries** for what this phase learned; (2) **replan checkpoint** (both in **Learning Ledger & Replan**, above). Then apply the mode × gate_tier matrix (see **Gate Tier** section above); whether an action may run at all was already decided by the pre-run manifest check (**Execution Loop**), so here nothing pauses:
  - `gate_tier: light` → proceed immediately in both modes: `✓ Phase N — <summary>`, no pause, no audit note.
  - `gate_tier: moderate` → proceed immediately in both modes (`✓ Phase N — <summary>`), and append `⚠ audit note: Phase N (moderate) auto-proceeded` to the phase log. No pause in gated mode.
  - `gate_tier: heavy` (its Priority-1 action was in the approved `## Manifest`, or the matrix alone made it heavy) → proceed immediately in both modes, `✓ Phase N — <summary>`; a matrix-only heavy phase also gets the `⚠ audit note`. Step C only records `✓` here: an out-of-manifest Priority-1 or owner-gate action never reaches this step, because the pre-run manifest check parked the phase before it ran (see Auto Mode Loop below).
  Update project.md: `current_phase += 1`.

- **⚠️** → append ledger entries (a `failure` or `constraint` entry for the gap, with evidence), increment retries. `🔍 Gap: <what's missing>`. Re-invoke with gap appended. A failed verification (a `✗` in Test & Verify or Job Verification) does not follow this ladder; it follows the fix-phase rule in **Learning Ledger & Replan**.
  - Retry schedule (agent phases): retry 1 → original tier; retry 2 → upgrade (Haiku→Sonnet, Sonnet→premium); retry 3 → go to **Rabbit Hole Prevention** (Sonnet-tier) or retry 4 → go to Rabbit Hole Prevention (Haiku-tier). Premium: retry 1 → premium; retry 2 → go to Rabbit Hole Prevention.
  - Inline phases: after 2 retries, escalate to agent/Haiku on retry 3, go to Rabbit Hole Prevention on retry 4.

- **❌** → write `✗ failed` and append a `failure` ledger entry. **Before** parking the phase, you MUST run the **Auto-Resolution Check & Human-Only Block Classifier** above. Only a block that passes the classifier (a concrete external dependency) may be parked — a locally-executable action (cross-project file write, reversible config write, a runnable script) is NOT a valid block: attempt it instead and retry. The retry ladder is unchanged: a ❌ that is not a classifier-confirmed external block follows the ⚠️ retry ladder and then Rabbit Hole Prevention; only a classifier-confirmed block is parked.
  - **Park, don't halt.** A genuine block is PARKED: write `parked_at: <ISO>`, `needs:`, `why:` and `to_clear:` into the phase block. Every phase that does not depend (directly or transitively) on the parked phase keeps running, in both modes; the parked phase and its dependents wait. Do not ask now: when no ready phase remains that is not parked or blocked behind a parked one, the run goes to Completion for the finished work and the owner is asked ONCE in the end review (**Review at the End**), with AskUserQuestion, the question starting `[owner-gate]`: `⏸ retry · skip · replan · abort · instruct · approve`, listing every parked phase with its `needs:`. This is the only prompt, also for a phase parked by the pre-run manifest check or an MCP gate: `approve` means the owner adds the action to the manifest (the new go that **On "go"** requires for a manifest addition), and the phase is then retried. When the owner resolves it, clear the park markers and continue. On resume, a parked phase whose `to_clear:` is now true is cleared and retried.
  - A failed verification (a `✗` in a Test & Verify phase or in Job Verification) is not a park: it follows the fix-phase rule in **Learning Ledger & Replan**.

**Auto-Insert Completion Reminder:** When updating `current_phase` in the ✅ checkpoint (Step C), check whether the task file has a `### Phase <n>: Completion` section. If it does not, Completion is next and has not been inserted yet. **Append immediately** to the task file, numbered one above the highest existing phase (`<n>` below):

```markdown

### Phase <n>: Completion [inline · ceremony]
status: pending
- [ ] §6b-direct review complete (verdict: PASS | PARTIAL | FAIL)
- [ ] §6d wiki ingestion (page: ___ | not persisted: reason)
- [ ] Shared Context updated (or "n/a — no new findings")
- [ ] Improvement Suggestions filed (or "none: reason")
```

Then log: `⚠️ Completion phase auto-inserted as Phase <n> — complete the checklist before archiving`.

This reminder makes it **impossible to forget** Completion: it's visibly in the task file, numbered, and ready to checkpoint like any other phase.

---

## Session Budget & Proactive Checkpoint

The Execution Loop's own bookkeeping (self-refresh, checkpoint writes) never shrinks the
parent session's transcript — it only grows, one phase at a time. Left unbounded, a long
chained task (task-breakdown-generated plans routinely chain 4+ phases per unit × 20+
units) accumulates enough turn history to hit the parent's context ceiling before
Completion, losing the run mid-execution with only partial `✓ complete` checkpoints and
no live session left to continue from them. The fix is a **proactive, deliberate yield**
at a clean phase boundary — never running until forcibly cut off.

```
BUDGET = 8   # phases per parent session before proactive checkpoint+yield
             # ponytail: fixed heuristic, not adaptive token accounting — tune BUDGET
             # (or weight heavy/premium phases higher) if 8 proves wrong in practice.
phases_this_session = 0
```

After every completed **batch** (never mid-batch — batches are already capped at 6, so
worst-case overshoot before the check fires is small and bounded) in both the Auto and
Gated loops below:

```
phases_this_session += <phases completed this batch>
if phases_this_session >= BUDGET:
  SELF_CHECKPOINT_AND_YIELD(ID)   # below — end this turn; do not loop further
```

**`SELF_CHECKPOINT_AND_YIELD(ID)`:** the task file's per-phase `status` list (already
written by Step C, above) is the entire checkpoint — nothing new to persist there. Confirm
it's current, print `⏸ Checkpointed at Phase <last ✓ complete> of <total_phases>. Session
budget reached — run "resume" to continue.`, and end the turn. The next `resume`
invocation (State File & Resume, above) picks up from the task file's phase statuses with
a small, bounded prompt — never a replay of this session's transcript. Resume also reads
the tail of the Learning Ledger (`{ID}-learned.md`) and `## Plan changes`, so a yield loses
no learning.

**The limit, stated plainly:** the Session Budget yield stays — a context limit cannot be
removed from inside a session. It is the one routine pause this skill does not eliminate; it costs
the owner a single "resume", never a question, and loses nothing.

**Stop hook (belt-and-suspenders):** a project-level `Stop` hook
(`.claude/settings.json` → `hooks.Stop`, script `.orchestrate/bin/checkpoint-on-stop.sh`)
guards the case where a session ends *without* a clean yield above — a user-initiated
stop or a hard cutoff mid-turn. It is idempotent: if `SELF_CHECKPOINT_AND_YIELD` already
ran, it's a no-op; it only matters for the unplanned-exit case.

---

## Auto Mode Loop

```
LOOP:
  1. Read task file — find ready phases
  2. None remain and none parked → Completion → exit loop
     None ready but some parked → step 7 (Completion for the finished work, then the end review)
  3. Launch ready phases: inline (direct) or agent (Agent tool), parallel if multiple
  4. Run Steps A/B/C for each (ledger write and replan checkpoint included)
  5. All ✅ → goto LOOP immediately
  6. ⚠️ → Step C ⚠️ branch, goto LOOP
  7. ❌ → checkpoint all ✅ in batch; a ❌ that is not a classifier-confirmed external block follows the ⚠️ retry ladder, then Rabbit Hole Prevention; PARK only a classifier-confirmed block (Step C ❌ branch), goto LOOP with the independent phases;
     when no ready phase remains that is not parked, run Completion for the finished work and the end review (this is also where step 2's parked branch lands); never ask before that
```

Never stop between steps 5 and 1 in auto mode: only the things named under **What asks or stops in the middle of a run** ever stop it (the Session Budget yield among them), and the out-of-manifest exception below parks a phase without stopping the loop.

**Out-of-manifest exception:** a phase whose declared scope holds a Priority-1 or owner-gate-category action that is NOT in the approved `## Manifest` (see **Gate Tier** and the pre-run manifest check) is parked before it runs even in auto mode, never self-approved, and the owner is asked once in the end review, not in the middle. An action inside the manifest, and everything else (`light`, `moderate`, matrix-only `heavy`), follows the loop unchanged in auto mode.

**Parallel batch mixed results:** checkpoint ✅ immediately; re-invoke ⚠️; a ❌ that is not a classifier-confirmed external block goes up the retry ladder and then Rabbit Hole Prevention; only a classifier-confirmed block is parked. The independent phases keep running.

## Gated Mode Loop

When a gated task runs (via "go" or "go auto" approval):

```
GATED:
  1. Mark registry `running`, start Execution Loop
  2. Run phases sequentially until all ✓ complete OR every remaining phase is parked or behind a parked one
     (a classifier-confirmed ❌ block parks that phase, any other ❌ follows the ⚠️ retry ladder, then Rabbit Hole Prevention; independent phases keep running; the one go already approved the plan and its manifest)
  3. **When no ready phase remains:** MUST transition to Completion for the work that finished, parked phases or not
  4. Run Completion (§6b-direct, §6d, context update, improvements)
  5. If any phase is parked, run the end review (**Review at the End**); archive and mark registry `complete` only when nothing is parked and the end review is answered
```

**Critical difference from auto mode:** gated tasks NEVER skip Completion, and the loop above is the same as auto mode's except that gated mode keeps the explicit "go" (not "go auto") as the approval. Parked phases do not hold Completion back: it runs for the finished work, and the owner is asked once afterwards. Completion is not optional.

---

## Review at the End

A question that needs the owner is asked before the go (critical ones, see Plan Presentation) or else judged by you through the whole run and reviewed ONCE at the end. Both modes behave the same.

- **Judge conservatively, record, continue.** The cases named "owner gate" in **Learning Ledger & Replan** never ask: see **Owner gate (meaning)** for the conservative choice and the `## Review at end` line. The conservative choice is never a Priority-1 or owner-gate-category action.
- **Park, never self-approve.** An action that cannot be done without the owner (a Priority-1 or owner-gate-category action outside the manifest: delete/overwrite, push/publish/share, money, privacy, a spec decision the owner said they want to make; a template `human` step (a phase marked `owner gate`); an MCP phase not covered by `mcp_preauthorized` or a manifest line) parks its phase with `needs:`/`why:`/`to_clear:`. Independent phases keep running, dependents wait, the run goes on to the end.
- **The end review.** When no ready phase remains, Completion runs for the finished work (its four items and the ONE digest). The digest gains a **Needs your review** list: every `## Review at end` decision with its source, every parked or skipped item with `needs:`, `why:` and `to_clear:`, and every phase left waiting behind a parked one. Then ask ONCE with AskUserQuestion, the question starting `[owner-gate]`, with the options approve, change or resolve per item (`⏸ retry · skip · replan · abort · instruct · approve` for a parked phase; `approve` on an out-of-manifest action adds it to the manifest, which is the new go that **On "go"** requires).
- **Complete only when nothing is parked.** Otherwise set the registry row to `needs_human` and do not archive the task file until the owner answers. Record each answer as a ledger `decision` entry, clear the park markers of the resolved phases and run them; reset Completion to `pending`, so it runs again for the added work, and archive when nothing is parked. A task with only `## Review at end` decisions also stays `needs_human` until the answer (Completion step 8).

---

## Completion — Mandatory Post-Execution Sequence

⚠️ **Completion is not optional.** Tasks are not truly complete until these steps are explicitly run. Do not archive a task, do not mark it complete in the registry, do not move on to the next task until §6b–§6d have been documented.

When no ready phase remains (every phase is `✓ complete`, or the rest are parked or waiting behind a parked one), Completion runs for the finished work. Archive and `complete` need nothing parked (see **Review at the End**); otherwise run steps 3 to 7, skip steps 1 and 2, set the registry row to `needs_human` and finish with the end review (step 8):

Completion's own bookkeeping (archive, registry, MANIFEST, Shared Context, wiki, backlog) is covered by the go and is not manifest-checked.

**Order of operations.** The numbered steps below are grouped by topic, not run in numeric order. The archive gate in step 1 requires the Completion phase to be `✓ complete`, and that needs all four of its checklist items, which steps 3 to 7 produce. So run steps 3, 4, 5, 6, 6b-direct, 6d and 7 first, mark the Completion phase `✓ complete`, and only then run step 1 (archive) and step 2 (registry).

**Timestamp contract (mandatory — History tab depends on this):**

Capture **once** at the start of Completion — never invent or round timestamps (forbidden: `T22:00:00Z`, `T12:00:00Z` unless that is the actual wall time):

```bash
COMPLETED_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
ARCHIVE_STAMP="$(date -u +%Y%m%d-%H%M%S)"
```

Use the **same** `COMPLETED_AT` for:
- registry `last_activity` (exact ISO, not the word `now`)
- verify log header: `=== Verification run ${COMPLETED_AT} ===`

Use the **same** `ARCHIVE_STAMP` for the archive filename prefix: `orchestrate-history/${ARCHIVE_STAMP}-${ID}-${slug}.md`

Use `date -u +%Y-%m-%d` (from `COMPLETED_AT`) for the MANIFEST date column.

On each phase checkpoint (Step C ✅), also set registry `last_activity` to `$(date -u +%Y-%m-%dT%H:%M:%SZ)` so partial progress is accurate.

**1. Archive task file:**

- **Pre-archive Completion gate (mandatory, run BEFORE anything else in this step):** verify the Completion phase (always the last phase, numbered `total_phases + 1`) is complete before archiving. Check the task file:
  ```bash
  if ! grep -q "^### Phase [0-9]*: Completion" .orchestrate/tasks/{ID}.md; then
    echo "ERROR: Completion phase section not found in task file"
    exit 1
  fi
  if ! grep -A 5 "^### Phase [0-9]*: Completion" .orchestrate/tasks/{ID}.md | grep -q "✓ complete\|status: complete"; then
    echo "ERROR: Completion phase is not marked ✓ complete"
    echo "All four checklist items must be completed before archiving"
    exit 1
  fi
  ```
  Refuse to archive if the Completion phase doesn't exist or isn't marked complete. This is a hard gate — do not proceed without it.

- **Pre-archive duplicate-existence check (mandatory, run BEFORE any `cp`/MANIFEST-append/`rm` below):** since another concurrent interactive session can legitimately be working the same project, check for an existing archive before writing one — the same check the Execution Loop's **Pre-execution duplicate-completion guard** (above) uses:
  ```bash
  ls .orchestrate/../orchestrate-history/*-"{ID}"-*.md 2>/dev/null   # or: grep -l "{ID}" orchestrate-history/*.md 2>/dev/null
  ```
  - **No hit:** proceed with the archive steps below unchanged — this is the common case.
  - **Hit (archive already exists for this ID):** skip the `cp`/MANIFEST-append/`rm` entirely — do not touch the archive file, do not append a duplicate MANIFEST line. Reconcile instead: confirm the registry row reflects `complete` (flip it if it still shows `running`), confirm a MANIFEST line exists for that archive filename (`grep` `orchestrate-history/MANIFEST.md`; do not append a second line if one is already present). Continue to step 2 (Update project.md registry) and the rest of Completion as normal — only the physical archive/copy/delete is skipped.
- Ensure `~/apps/ai-console/orchestrate-history/` exists.
- Copy `.orchestrate/tasks/{ID}.md` → `orchestrate-history/${ARCHIVE_STAMP}-${ID}-<slug>.md` (use `ARCHIVE_STAMP` from timestamp contract above — not a separate guessed time)
- Add `tags:` line to archive copy, and a `usage:` block listing one line per phase from the log its `result_log:` names, not the phase number (phase number, role, model, total_tokens, tool_uses, duration_ms; `inline` for inline phases), so a later archive search can compare roles on real work.
- **Mandatory:** Append one line to `orchestrate-history/MANIFEST.md` in the canonical format `YYYY-MM-DD | filename | summary | tag1, tag2` via a direct file edit — validate the date format and reject any field containing `|` before writing. Skipping MANIFEST breaks History search — never omit it.
- Delete original task file from `.orchestrate/tasks/`.
- **Pre-archive files_changed self-check (mandatory, run BEFORE copying/deleting):** if ANY phase's `files_changed` (from `.orchestrate/logs/{ID}-phase*.log` or the phase's `## PHASE OUTPUT` block) was non-empty, the task file MUST already have a top-level `files_changed:` line. Check with `grep -q '^files_changed:' .orchestrate/tasks/{ID}.md`. If the grep fails but any phase shows non-empty `files_changed`, derive the union of paths from the phase blocks/logs and insert a `files_changed: <union>` line into the task file NOW, before archiving — do not proceed to archive/delete until the line is present. This catches the exact omission (an inline phase that changed files but never wrote the top-level line) that silently causes §6b-direct/§6d to think nothing changed.
- **Self-check before marking complete:** archive file exists on disk AND matching MANIFEST line was appended (grep `filename` in MANIFEST.md).
- **No duplicate registry rows** for the same task — if a job is re-registered under a new ID, remove or alias the stale row.
- **Cross-project task summaries** (and archive MANIFEST lines) must include the project slug (e.g. `sy-promotion`) so History search finds them.

**2. Update project.md registry:** only when nothing is parked, set `status: complete` (after the end review is answered, step 8; at once when there is nothing to review), `last_activity: <COMPLETED_AT>` (the exact ISO from timestamp contract — never a rounded placeholder).

> **Registry-row invariant (every writer/checker MUST hold this).** A valid data row is `| ID | summary | mode | phase | status | last_activity |` — exactly 8 `|`-fields with an EMPTY trailing `$8`. The canonical *structural* check is `awk -F'|' 'NF!=8 || $8!=""'` — a bare `NF!=8` is INSUFFICIENT because the historic phantom-timestamp corruption (`... | last_activity | new_ts`, no trailing pipe) is NF==8 with a NON-empty `$8` and a bare check misses it.
>
> **NF==8 is NECESSARY but NOT SUFFICIENT.** A *field-shift* corruption — e.g. an off-by-one awk update that overwrites the `mode` column with a phase number (`auto`→`2`) — preserves the 8-column count AND the empty trailing `$8`, so it sails past the structural check while the row is semantically corrupt. Every checker MUST therefore ALSO assert a value DOMAIN on the two enum columns: **mode (awk `$4`) ∈ {auto, gated}** and **status (awk `$6`) ∈ {pending, running, awaiting_go, awaiting_critic, complete, failed, needs_human}**. The full check is additive: `NF!=8 OR $8!="" OR mode∉domain OR status∉domain`. (The structural breach can be auto-repaired by collapsing columns; a field-shift cannot — the value is genuinely wrong — so it surfaces as a WARNING for a human.) Update rows IN PLACE (never append a column).
>
> **Row updates — use the `Edit` tool, reproduce the column format byte-for-byte.** There is no helper script — every session, tend-driven or interactive, updates registry rows via a direct `Edit` on `project.md`. The replacement MUST reproduce the exact column format (same field order, same spacing/padding around each `|`-delimited field) — not a freehand rewrite — or it will silently introduce the field-shift corruption described above. Update rows IN PLACE; never append a column.
>
> **If `Edit` itself is denied by the permission classifier — retry once, then stop and ask.** Retry the identical `Edit` call once, since denials can occasionally be transient. If it is still denied, STOP: do not attempt a workaround (`Bash` `echo`/`sed`, an alternate tool) to land the same change — that would defeat the denial's stated intent. Surface the exact planned patch to the human via `AskUserQuestion` and wait for out-of-band permission, then retry the identical `Edit` call.
>
> If `Edit` is unavailable for some other reason, fall back to hand-rolled awk using the field map below:
> ```bash
> # awk field map for a data row:  $1="" $2=ID $3=summary $4=mode $5=current_phase $6=status $7=last_activity $8="" (trailing)
> awk -F'|' -v OFS='|' -v id="$ID" -v ts="$(date -u +%Y-%m-%dT%H:%M:%SZ)" '
>   /^\|[[:space:]]*[0-9]/ && NF==8 {
>     rid=$2; gsub(/^[[:space:]]+|[[:space:]]+$/,"",rid)
>     if (rid==id) { $6=" complete "; $7=" " ts " " }   # $4=mode $5=current_phase $6=status $7=last_activity
>   }
>   { print }
> ' "$PROJ" > "$PROJ.tmp" && mv "$PROJ.tmp" "$PROJ"
> ```

**3. Update Shared Context** — see section below. Start from the Learning Ledger: promote every `scope: project` entry (`.orchestrate/logs/{ID}-learned.md`) to Shared Context, to the §6d wiki write, or to the improvement backlog (step 7), instead of rebuilding them from the phase logs.

**4. Auto-Verification Run:**

If the plan included a Test & Verify phase and its log (`.orchestrate/logs/{ID}-verify.log`) was already written by that phase, use its results directly — skip re-running. Otherwise, run automated checks now and write results to `.orchestrate/logs/{ID}-verify.log`:

```bash
# Detect and run test/build commands (try each; skip if not found)
VERIFY_LOG=".orchestrate/logs/${ID}-verify.log"
echo "=== Verification run $(date -u +%Y-%m-%dT%H:%M:%SZ) ===" >> "$VERIFY_LOG"

# Check declared output files exist
for f in <files_changed from all phases>; do
  [ -f "$f" ] && echo "✓ $f" >> "$VERIFY_LOG" || echo "✗ MISSING: $f" >> "$VERIFY_LOG"
done

# Auto-detect and run test/build commands (try each in order; stop at first match)
if [ -f "package.json" ]; then
  (npm test 2>&1 | tail -20) >> "$VERIFY_LOG" || true
  (npm run build 2>&1 | tail -20) >> "$VERIFY_LOG" || true
elif [ -f "pyproject.toml" ] || [ -f "setup.py" ]; then
  (python -m pytest --tb=short -q 2>&1 | tail -20) >> "$VERIFY_LOG" || true
elif [ -f "Makefile" ]; then
  (make test 2>&1 | tail -20) >> "$VERIFY_LOG" || true
elif [ -f "go.mod" ]; then
  (go test ./... 2>&1 | tail -20) >> "$VERIFY_LOG" || true
else
  echo "no test runner detected — skipping" >> "$VERIFY_LOG"
fi

echo "=== done ===" >> "$VERIFY_LOG"
```

Classify verify result: **✓ passed** · **⚠ warnings** · **✗ failed**. Include result in Job Verification block. If `✗ failed` and failure is caused-by-change: apply the fix-phase rule (see **Learning Ledger & Replan**) before archiving — insert a fix phase before Test & Verify (at most 2 per task); after the cap, park Test & Verify with `needs: owner decision on verification gaps`, write the `## Review at end` line (see **Owner gate (meaning)**) and go on; the end review asks. If Completion already started, Completion stays last with its checkboxes unchecked, and the failed verify phase is re-run before Completion continues.

**5. Job Verification:**
```
── Job Verification ──────────────────────────────
Task:           <original task>
Phases:         X complete · Y failed/skipped
ACs covered:    ✓ Phase N · ✗ Phase N · N/A Phase N
Outputs exist:  <each declared output — present / missing>
Verify run:     ✓ passed | ⚠ warnings | ✗ failed | skipped
Regressions:    none · or <description>
Confidence:     high | medium | low
──────────────────────────────────────────────────
```

If any ✗ AC: do not gate on the spot. Apply the fix-phase rule from **Learning Ledger & Replan** — insert a fix phase for the failing criterion (at most 2 per task) and run it; only when the cap is spent, park Test & Verify with `needs: owner decision on verification gaps` and write the `## Review at end` line (no separate gate, no extra fix phase). Low confidence alone (no ✗) goes to the Goal Self-Assessment, not a fix phase. Completion itself stays mandatory: when a fix phase is inserted here, Completion stays last, its checkboxes stay unchecked until the re-run of the verify phase passes, and steps 4 and 5 are run again.

**6. Goal Self-Assessment:**

After verification, assess whether the original task goal was fully met by reviewing all phase outcomes.

**Trigger:** run always at completion. Declare a gap if ANY of:
- A phase has `✗ criterion` in `acceptance_criteria_met`
- A phase had a `PARTIAL` verdict that was accepted without re-run
- Overall job confidence is `low`

**Output block:**
```
── Goal Self-Assessment ──────────────────────────
Goal:      <original task prompt>
Delivered: <one-line summary of what was actually completed>
Verdict:   ✓ goal met | ⚠ partial | ✗ gap detected
Gap:       <concise description of what was not delivered>  ← omit if met
Follow-up: <what remains, specific enough to hand off as a new task> | none
──────────────────────────────────────────────────
```

**If a gap is detected, state it clearly and stop there** — do not auto-file a follow-up task. Since execution is manual and synchronous, the human reading this output is right here; describe what remains specifically enough that they can start a new task for it themselves (a plain-English description is enough — Phase Classification handles the rest) if they want it done. Never leave a gap unstated to avoid the auto-filing step this replaced — a described-but-not-started gap is fine; a silently-dropped one is not.

**6b (removed 2026-08-09).** This step used to auto-enqueue a `kind: review` + `kind: tests` follow-up ticket for every code-changing task, executed by a later async tend cycle. That infrastructure — the async tend model, `.orchestrate/bin/*.sh` helper scripts, and the draining mechanism — was removed entirely on 2026-08-09. The `.orchestrate/bin/` directory is confirmed **entirely empty and intentionally so** (see "Removed: async tend/inbox infrastructure" at the top of this file). **§6b-direct below is now simply how this works**, not a fallback.

**6b-direct. Direct independent review (code-changing tasks only) — mandatory, self-contained, never silent:**

This step exists because the async infrastructure that used to defer review to a later tend cycle (§6b, above) is gone and will not return. Instead of a deferred follow-up ticket, this step runs an independent review **synchronously, in the current session**, as an inline Agent() dispatch with no context from the implementation phases. The "tests" half of §6b's original job is already covered by Completion step 4 (Auto-Verification Run), which runs the project's test/build commands synchronously — this step adds the independent-review piece.

Run this step for every `complete` task whose aggregate `files_changed:` contains ≥1 code/test/script/config file (`*.ts *.js *.py *.go *.sh *.sql *.yaml *.json` … `Dockerfile Makefile`), EXCLUDING pure docs/log/registry/archive/control-plane paths (`*.md *.txt`, `.orchestrate/logs/**`, `.orchestrate/project.md`, `orchestrate-history/**`, `MANIFEST.md`). A zero-code-change task (pure docs/query) skips this step — say so in the required output line below, don't omit it.

- **Mechanism:** dispatch a fresh `Agent()` call with **no shared context from the implementation phases** — the same independence trick task-breakdown's Challenge phase uses (a fresh Agent-tool dispatch has no memory of the implementing phase's own reasoning, only its written output) — instructed to review the actual diff (`files_changed:` across all phases) against: (1) the task's stated Acceptance Criteria, (2) any Out-of-Scope/Prohibitions boundary named in the task file, (3) general correctness (obvious bugs, missed edge cases, security issues). The reviewer reports a verdict: **PASS** (no issues), **PARTIAL: \<gap\>** (non-blocking issues worth noting), or **FAIL: \<reason\>** (a real problem the implementation missed).
- **FAIL handling:** a FAIL verdict does not itself reopen completed phases or block archiving — every implementation phase has already run by the time this step fires. Record the FAIL verbatim in the required output line below; if it's substantive, mention it in Step 7's Improvement Suggestions output too, same as any other Completion-time finding.
- **Required Completion output line (never silent):**
  ```
  Review: <PASS | PARTIAL: <gap> | FAIL: <reason>> (independent Agent() dispatch) | not reviewed: <one-line reason>
  ```
  The `not reviewed:` branch fires only when the code-change predicate didn't trigger (a docs-only/zero-code-change task) — state that plainly rather than omitting the line.

**6c (removed 2026-08-09).** This step used to auto-enqueue a `kind: wiki-sync` follow-up ticket for every completed task, executed by a later async tend cycle. Same removal as §6b — **§6d below is now simply how this works.**

**6d. Direct Wiki Ingestion (task state into a wiki page) — mandatory, self-contained, never silent:**

Run this step for every `complete` task, at the end of Completion, before Improvement Suggestions (7).

**Step 1 — decide if this is worth persisting.** Reuses the exact judgment `grounded-investigate/SKILL.md`'s own Step 6 ("Persist to Wiki") already applies — don't reinvent a second philosophy:
- **Persist** when the task involved an architectural/design decision, a non-obvious fact about the environment or codebase (especially one that contradicts existing documentation), a corrected mistaken assumption, or a reusable pattern/lesson a future session would otherwise have to re-derive.
- **Skip the write** when the outcome is routine/mechanical — a scheduled sync with nothing new to report, a one-line config bump, applying an already-documented pattern with no new information.
- **Never skip silently either way.** Whichever branch this lands in, the Completion output MUST carry the `Wiki:` line specified below — a skip is a stated, one-line decision, not an absence.

**Step 2 — if persisting, choose *how*, in this precedence order:**
1. **Existing closely-related page, still `lifecycle: active`.** Check the vault's `index.md` for a page already covering this exact subsystem/decision thread (same topic, same skill, same ongoing redesign). If one exists, append an `## Update — <ISO>` section to it instead of creating a duplicate — do not restate the page's original content, just add what's new.
2. **Substantial, self-contained new decision or finding, no existing page fits.** Use the `wiki-capture` skill — it classifies the content, rewrites it as declarative knowledge, and produces a properly cross-linked page. Prefer it over hand-rolling a page.
3. **Routine/operational outcome that's still worth a trace, but doesn't rise to (1) or (2).** Fall back to the topic-page-append mechanism this step used to be the only option: extract the task's **topic** (tags, title keywords, or project context), resolve it to a page path (e.g. `rate-limiting` → `$VAULT/Rate Limiting.md` or `$VAULT/topics/Rate Limiting.md`, falling back to `$VAULT/Orchestration/Completed Tasks.md` if no topic resolves), distill the task state (the live `.orchestrate/tasks/{ID}.md`; step 1's archive has not been written yet when this step runs), and append `## Completed: <task summary> — <ISO>` with phase summaries and key learnings as bullets — creating the page with `## Overview`/`## Completed Tasks` sections if it doesn't exist yet.

**Step 3 — mandatory `log.md` line, regardless of which path above was used.** Append one `CAPTURE` line to `$VAULT/log.md` (the `wiki-capture` skill's own protocol does this automatically for path 2 — for paths 1 and 3, which don't have their own logging protocol, append it manually: `- [<ISO>] CAPTURE type=<update|routine> page="<path>" title="<title>" task=<ID>`). A wiki write with no `log.md` trace is exactly the gap that motivated writing this step out explicitly (a prior task's page-append happened without one).

**Step 4 — required Completion output line (never silent):**
```
Wiki: persisted to <page path> (<method: existing-page-update | wiki-capture | topic-page>) | not persisted: <one-line reason>
```

**Idempotency:** re-running on an already-ingested task is a clean no-op — check for an existing `## Completed: <task summary>` (path 3) or `## Update — <ISO>` (path 1) section keyed to this task's ID before writing again.

**7. Improvement Suggestions:**

Print the suggestions block to the user:
```
── Suggestions ───────────────────────────────────
Orchestrator:
  • <suggestion — or "none (reason: <one line>)">
Skills invoked:
  • [/skill-name] <suggestion — or "none (reason: <one line>)">
──────────────────────────────────────────────────
```

**Default: write an improvement file.** "None" requires an explicit stated reason. Dedup prevents noise — let dedup be the gate, not your judgment.

**Write an improvement file when ANY of the following are true:**
- A phase required a retry (even retry 1)
- A phase was accepted as PARTIAL without re-run
- A blocker was noted (pre-existing or caused-by-change)
- A gap was declared in the Goal Self-Assessment block
- A new failure mode, workaround, or non-obvious constraint was discovered
- A SKILL.md rule was ambiguous, missing, or required interpretation during this task
- The task surfaced a pattern that would make future tasks faster if documented

**"None" is valid only when ALL of the following hold:**
- Zero retries across all phases
- All phases: PASS, high or medium confidence, no blockers
- No new patterns or failure modes observed
- No ambiguity required interpretation

When outputting "none", always append a one-line reason: `none (reason: 0 retries, all PASS, nothing new observed)`.

For each qualifying suggestion, append an entry to `skill-improvement-backlog.md` (project root) — this is the canonical improvement queue; it's a plain file a human or a later task-orchestrate session reads directly, no drain mechanism needed.

**Dedup before appending** — skip if an existing entry has ≥70% word overlap with the normalized suggestion title, or the same `triggered_by: <this task ID>` value.

**Entry format:**
```markdown
## <improvement title>
triggered_by: <task ID>
applies_to: <path in ai-toolbox — e.g. skills/task-orchestrate/SKILL.md, skills/<name>/SKILL.md>

Observation: <what was seen — retry count, gap text, repeated partial verdict>
Change: <specific change — name the file, section, behavior>
Acceptance: <how to verify the change landed — e.g. "sync.sh run, installed SKILL.md reflects it">
```

**Doc-coupled tests — update assertions alongside intentional documented-behavior edits.** `skills/task-orchestrate/tests/test-task-orchestrate.sh` contains `skill_has` assertions that grep for **literal SKILL.md prose**. These are doc-conformance guards, not behavioral regressions: when you deliberately reword documented behavior, the matching `skill_has` pattern will FAIL until you update it to the new wording. Treat such a failure as "the doc-conformance test caught my edit," not a bug — re-point the assertion at the new text in the same change.

**Output — ONE digest at the end** (not a stream of questions or interim reports):
```
TASK COMPLETE — <task>
✓ Phase 1 [inline · simple] — <summary>
✓ Phase 2 [agent/Sonnet] — <summary>
Outputs: <list>
Digest: decided <n> (<the decided: lines>) · plan changes <n> (<the ## Plan changes lines>) · parked <n> (<phase, needs, how cleared>) · promoted learnings <n> (<ledger ids → Shared Context | wiki | backlog>)
Needs your review: <every `## Review at end` line with its source · every parked or skipped item with needs / why / to_clear · every phase waiting behind a parked one>   ← omit when nothing is parked or decided for review
```

**8. End review (only when `## Review at end` has lines or a phase is parked).** Ask ONCE as described in **Review at the End**: AskUserQuestion, the question starting `[owner-gate]`, with the digest's "Needs your review" list and the options approve, change or resolve per item. Registry row `needs_human` and no archive until the owner answers; answers become ledger `decision` entries and the resolved phases resume. When only `## Review at end` decisions exist and nothing is parked, the question is still asked once, BEFORE archiving; the registry stays `needs_human` until the answer, then the task is archived and marked `complete`. An answer that changes a decision is recorded as a ledger `decision` entry and applied under `## Plan changes`, and the affected phase is re-run before archiving. With nothing parked and nothing to review, `complete` and archive at once.

---

## Shared Context Update

After every task completion, extract durable project knowledge and append it to `project.md ## Shared Context`. This is what makes future tasks smarter — don't skip it.

What to append (only if genuinely new and not already there):
- **Architectural decisions** made during this task ("using Postgres for X, not ClickHouse")
- **API/service behavior** discovered ("endpoint Y returns 429 after 100 req/min")
- **Recurring constraints** ("all migrations must be backward-compatible with the running service")
- **Conventions established** ("new files in this module use camelCase, not snake_case")
- **Known failure modes** ("bfs find does not support -newermt; use -mmin instead")

What NOT to append:
- Task-specific details that don't apply to other tasks
- Information already in the codebase or CLAUDE.md
- Anything ephemeral

Format — append as bullets under a dated heading:
```markdown
### {YYYY-MM-DD} — {task summary}
- <finding 1>
- <finding 2>
```

---

## Rabbit Hole Prevention

After 4 retries (3 for Sonnet-tier, 2 for premium-tier):

```
⚠️ Phase N appears stuck (<diagnosis>).
Revised plan:
[re-planned phases from N onward]
```
Adopt the revised plan through the replan checkpoint (**Learning Ledger & Replan**) when it stays inside the envelope — record it under `## Plan changes` and continue. Only a revision that leaves the envelope, or a replan beyond the 3rd, is an owner gate (see **Owner gate** in Learning Ledger & Replan): it is not adopted, nothing asks, the stuck phase is parked and the `## Review at end` line records the revision as the alternative; the end review (**Review at the End**, `⏸ retry · skip · replan · abort · instruct · approve`) offers it, where "adopt" is the `replan` option.

Distinguish **compression-loss** (context compressed 3+ times → suggest splitting phase) vs **execution-stuck** (same error repeating → suggest replan or manual intervention).

---

## MCP Gates

Annotate MCP phases `[MCP: service-name]`. Pre-authorize at plan time via `"go auto, approve MCP: X, Y"`, or name the connector in a `## Manifest` line. Mid-flow nothing asks: an MCP phase not covered by `mcp_preauthorized` or a manifest line is PARKED (`needs: owner approval to use <connector>`), never self-approved; independent phases keep running and the end review asks.

---

## Quick Reference

```bash
# New task — plan it, review, then say "go" or "go auto" to run it immediately
/task-orchestrate "refactor auth in gjw-web-fe to use JWT"

# Resume — list active tasks and pick one
/task-orchestrate resume

# Check project status
cat .orchestrate/project.md

# See all active tasks
ls .orchestrate/tasks/

# See phase-by-phase logs for a task
ls .orchestrate/logs/{ID}-phase*.log
```
