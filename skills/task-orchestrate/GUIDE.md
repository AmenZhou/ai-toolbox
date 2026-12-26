# task-orchestrate — Use Cases & Guidance

A unified project orchestrator that plans and executes tasks in structured phases, keeps shared context across all work in a project, and watches for stalls automatically. One skill replaces what used to require both `/task-orchestrate` and `/task-supervisor`.

---

## Mental Model

Think of it as three things in one:

1. **Planner** — breaks your task into phases, routes each to the right executor (inline or agent), sets acceptance criteria, runs a critic on each result
2. **Project memory** — maintains `.orchestrate/project.md` per project with shared context that carries forward across every task you ever run there
3. **Watchdog** — a `tend` mode that runs every 30 minutes via launchd, drains the inbox, advances stalled auto-mode tasks, and notifies you when gated tasks need your `go`

---

## First Time Setup

**Install the heartbeat (once per machine):**

```bash
PROJECT_DIR="$HOME/apps/my-project"   # adjust to your project root
bash skills/task-orchestrate/bin/install-launchd.sh
```

Set `RUNNER=cursor` or `RUNNER=claude` in `.orchestrate/agent.conf` to choose the headless agent.

After this, you never need to start a loop or supervisor again. The watchdog runs in the background permanently.

**Initialize a project (first task in any repo):**

The `.orchestrate/` directory is created automatically the first time you run a task in that directory. Nothing to do manually.

---

## Core Workflow

### Running a task

```
/task-orchestrate "your task description"
```

The orchestrator:
1. Reads `## Shared Context` from `project.md` (if it exists) — uses prior decisions to inform the plan
2. Pulls a bounded `/wiki-context-pack` slice (~1500 tokens, cached in the task file's `## Wiki Context` section) unless the task is itself a wiki-maintenance job, degrading gracefully if the pack is unavailable
3. Classifies complexity and breaks the task into 2–6 phases
4. Presents the plan with its `decided:` lines, a `## Manifest` of gated actions, and only the critical questions
5. Waits for your `go` or `go auto` (one go approves the plan and the manifest)

**`go`** — gated mode: runs the plan; outside the manifest the phase is parked and the owner is asked once, when nothing else can run: the review at the end.
**`go auto`** — auto mode: runs all phases end-to-end; a blocked phase is parked while independent phases continue, and you are asked once, at the end, after Completion has run for the finished work.

Both modes ask nothing in the middle except the go, the Permission Check and the critical questions before the go (the Session Budget yield is a `resume`, not a question). What would have asked is decided conservatively by the orchestrator and listed under `## Review at end`; an action that needs you (delete, push, money, privacy, a `[human]` step, an MCP phase you did not pre-approve) is parked, never self-approved. At the end you get one **Needs your review** list and one question.

### What happens after you walk away (auto mode)

The launchd heartbeat fires every 30 minutes. If the task stalled at `awaiting_critic` (e.g. the session closed mid-phase), `tend` picks it up, runs the critic inline, and continues. You get a push notification when it acts.

### Reviewing results

```bash
cat .orchestrate/project.md       # registry + shared context
ls .orchestrate/tasks/            # active task files
tail -f .orchestrate/logs/heartbeat.log   # what tend did
```

---

## Use Cases

### 1. Single focused task with oversight

Use gated mode when you want the explicit `go` and the manifest to be the checkpoint — code review, database migrations, anything where a bad phase would be costly to undo. Read the `## Manifest` before you say `go`: it lists the pushes, deletes, downloads and spend the run may do without asking again.

```
/task-orchestrate "add Stripe webhook handling to the payments service"
> go
```

Phases then run without a per-phase pause. A phase whose action is outside the manifest is parked before it runs, and you are asked once, in the review at the end (after Completion for the finished work), with `⏸ retry · skip · replan · abort · instruct · approve` (answer "approve" by adding the action to the manifest; the phase is then retried). Nothing runs without your explicit `go`.

---

### 2. Long task you want to run unattended

Use auto mode for well-scoped work you trust to run end-to-end. Walk away; the heartbeat keeps it moving.

```
/task-orchestrate "migrate the DSP campaign service to the new billing API"
> go auto
```

The orchestrator runs all phases and handles critic assessments inline; outside the manifest the phase is parked and the owner is asked once, when nothing else can run. You come back to either `TASK COMPLETE` or a "Needs your review" list (parked items and the decisions made for you) with one question.

---

### 3. Multiple tasks in one project

Run several tasks in the same project directory. Each shares the same `project.md` so they benefit from accumulated context.

```bash
cd ~/apps/my-project

/task-orchestrate "add dark mode support"
> go auto

/task-orchestrate "fix the accessibility issues from the a11y audit"
> go auto
```

When the first task completes, it appends what it learned to `## Shared Context` — e.g. "Tailwind dark: prefix is configured globally, individual component overrides are not needed". The second task reads this before planning and adjusts accordingly.

---

### 4. Queue tasks via inbox (fire and forget)

Drop tasks into `.orchestrate/inbox/` without even opening a session. The next tend cycle picks them up, registers them, and notifies you.

```bash
echo "write unit tests for the auth module — target 80% coverage" \
  > .orchestrate/inbox/auth-tests.md

echo "generate a migration script to add indexes to DSP campaigns table" \
  > .orchestrate/inbox/campaign-indexes.md
```

Next time tend fires (within 30 minutes): you get a push notification listing the queued tasks. Go to a session and type `go` or `go auto` to start each one.

---

### 5. Cross-project orchestration from a shared directory

From a parent directory, the heartbeat processes all projects at once. You can queue tasks across multiple repos:

```bash
echo "refactor auth" > ~/apps/project-a/.orchestrate/inbox/auth.md
echo "add rate limiting" > ~/apps/project-b/.orchestrate/inbox/rate-limit.md
```

Both get picked up by the same tend cycle.

---

### 6. Resuming after a break

```
/task-orchestrate resume
```

Lists all active tasks across `.orchestrate/tasks/`. Pick one by ID to continue. If the task has `manifest_approved:` set (gated or auto), it continues without a new go: the go was already given, so the Session Budget yield costs one resume, never a question. A task still `pending` or `awaiting_go` is re-presented and waits for `go`.

---

## Shared Context — What It Is and Why It Matters

`## Shared Context` in `project.md` is the key feature that makes the orchestrator smarter over time. After every task completes, the orchestrator extracts durable findings and appends them.

**What gets recorded:**
- Architectural decisions ("we use Postgres for X, not ClickHouse — see decision doc")
- API/service behavior discovered ("the billing API returns 429 after 100 req/min")
- Recurring constraints ("all DB migrations must be backward-compatible with the live service")
- Conventions established ("new files in this module use camelCase")
- Known failure modes ("bfs find does not support -newermt; use -mmin")

**What it's used for:**
Every new task's planning phase reads Shared Context first. The orchestrator incorporates it into phase design, acceptance criteria, and agent prompts. An agent working on phase 3 receives the Shared Context verbatim so it doesn't re-learn what a prior task already figured out.

**What it isn't:** a log of what happened. Task-specific details that won't apply to future work don't belong here. That's what the archive (`orchestrate-history/`) is for.

---

## Gated vs Auto Mode

| | Gated (`go`) | Auto (`go auto`) |
|--|--------------|------------------|
| After each ✅ phase | Continues immediately | Continues immediately |
| Action outside the manifest | Phase is parked before it runs, never self-approved; reviewed once at the end | Same |
| On ⚠️ gap | Retries up the ladder, then goes to Rabbit Hole Prevention (replan inside the envelope; outside it the conservative choice is taken and listed for the end review) | Same |
| On ❌ failure | Retries up the ladder, then Rabbit Hole Prevention; only a classifier-confirmed external block parks the phase (independent phases keep running, reviewed once at the end) | Same |
| MCP phases | Parked unless pre-approved by a manifest line | Pre-approved with `go auto, approve MCP: <list>` or a manifest line; otherwise parked |

**Rule of thumb:** use `go auto` for tasks where you've done similar work before and trust the plan. Use `go` for new territory, risky changes, or anything touching production.

---

## Automatic Review + Tests Enforcement

Every task that **changed code** is guaranteed an independent review pass and test pass — on top of the inline critic and Test & Verify gate that run inside the authoring session (this *supplements*, it does not replace them).

When a code-changing task completes, the orchestrator auto-enqueues two follow-up inbox tickets into the canonical ai-console inbox:

- a `kind: review` ticket — a fresh tend cycle runs an independent code-change review over the diff
- a `kind: tests` ticket — a fresh tend cycle authors/runs tests for the changed files

Both land `mode: auto` (no human `go` needed) and are drained like any other inbox task.

| Detail | Behavior |
|--------|----------|
| Trigger | Fires only when `files_changed` contains real code/script/config (not pure docs/log/registry/archive changes) |
| Anti-recursion | Every generated ticket carries a `followup_for: <source-ID>` header; a task that already has `followup_for:` enqueues **nothing**, so review/tests tickets never breed more |
| Idempotent | Dedups on the `(followup_for, kind)` pair across inbox, registry, and history — a re-run never piles up duplicates |
| Authoritative path | The deterministic `finalize-completed-tasks.sh` reaper calls `enqueue-review-and-tests.sh`, so unattended `tend` enforces it even if the authoring session dies mid-Completion |

---

## When the Orchestrator Stops Itself (needs_human)

The orchestrator parks a phase (in both modes) only when the block is a classifier-confirmed external one; any other failure follows the retry ladder first. It keeps running every phase that does not depend on the parked one, and asks you once, in the review at the end after Completion has run for the finished work (the task is `needs_human` and not archived until you answer), when:
- A phase hard-fails after retries and the block is a concrete external dependency
- The rabbit-hole limit is hit (4 retries on the same phase): the orchestrator replans inside the envelope on its own; when the revised plan leaves the envelope (Goal, Rules, Out of Scope, manifest, final acceptance criteria) or would be beyond the 3rd replan it is not adopted, the phase is parked and the choice is listed for the end review

You'll see: `⏸ retry · skip · replan · abort · instruct · approve`

- **retry** — re-run the phase as-is
- **skip** — mark it failed, continue (shows dependent phases that will be skipped)
- **replan** — generate a revised plan for the remaining phases
- **abort** — archive and stop
- **instruct** — you provide a correction, orchestrator re-runs with it
- **approve** — add the parked action to the manifest, then re-run the phase

---

## File Reference

| File | Purpose |
|------|---------|
| `.orchestrate/project.md` | Control plane: shared context + task registry |
| `.orchestrate/tasks/{ID}.md` | Active task: phase plan, status, captured output |
| `.orchestrate/inbox/` | Drop zone: `.md` files here are registered by next tend |
| `.orchestrate/inbox/processed/` | Inbox items after registration |
| `.orchestrate/logs/heartbeat.log` | One line per tend cycle |
| `orchestrate-history/` | Archived completed task files |
| `orchestrate-history/MANIFEST.md` | One-line index of all archived tasks |
| `.orchestrate/.tend.lock` | Concurrency lock (auto-deleted after each cycle) |

---

## Quick Reference

```bash
# Start a task
/task-orchestrate "your task here"

# Resume any active task
/task-orchestrate resume

# Run watchdog manually
/task-orchestrate tend

# Queue a task without opening a session
echo "task prompt" > .orchestrate/inbox/task-name.md

# Check project status
cat .orchestrate/project.md

# Watch heartbeat activity
tail -f .orchestrate/logs/heartbeat.log

# Search past tasks
grep -r "keyword" ~/apps/my-project/orchestrate-history/
cat ~/apps/my-project/orchestrate-history/MANIFEST.md
```

---

## Migrating from the Old Two-Skill Setup

If you have existing `.task-orchestrate-state-*.md` files in a project:

```bash
# Create the new layout
mkdir -p .orchestrate/tasks .orchestrate/inbox .orchestrate/logs

# Move existing state files
mv .task-orchestrate-state-*.md .orchestrate/tasks/ 2>/dev/null

# Create project.md (the orchestrator will seed Shared Context from history)
/task-orchestrate resume
```

If you were using `task-supervisor`: that skill is deprecated. The `.supervisor-state.md` file can be deleted — active tasks should be re-registered via inbox or direct invocation.

---

## Related

- [Orchestrate inbox workflow](../../../ai-console/docs/orchestrate-inbox-workflow.md) — mermaid diagram, gated vs auto paths, ranked improvements
