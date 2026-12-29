# task-orchestrate — Use Cases & Guidance

A project orchestrator that plans a task in phases, runs it in your session, and keeps shared context across all work in a project.

---

## Mental Model

1. **Planner** — breaks your task into phases, routes each to an executor (inline or agent), sets acceptance criteria and checks each result
2. **Project memory** — `.orchestrate/project.md` holds the task registry and shared context that carries forward to every later task

Execution is manual and synchronous: you plan, say `go`, and it runs in that session. Nothing runs in the background.

---

## What stops a run

Only three things:

1. **The go** — you approve the plan and its `## Manifest`.
2. **The preflight questions** — asked one at a time, before the go.
3. **The review at the end** — one **Needs your review** list and one question, after Completion has run for the finished work.

(A tool call that the harness itself denies is outside the skill's control.)

---

## Running a task

```
/task-orchestrate "your task description"
```

The orchestrator:

1. Reads `## Shared Context` from `project.md`
2. Pulls a bounded `/wiki-context-pack` slice (about 1500 tokens, kept in the task file) unless the task is itself wiki maintenance
3. Breaks the task into phases
4. Runs the **preflight**: for every phase it lists questions, inputs, logins, connectors, downloads, ports, spend cap and gated actions, checks read-only what it can, and asks you the critical questions
5. Presents the plan with its `decided:` lines and `## Manifest`
6. Waits for your `go` or `go auto`

**`go`** runs the phases one at a time. **`go auto`** also runs independent phases in parallel and accepts MCP pre-approval (`go auto, approve MCP: <list>`). In both, outside the manifest the phase is parked and the owner is asked once, when nothing else can run: the review at the end. A parked action is never self-approved.

A review of finished work that a template marks as `human` does not stop the run: it is listed for the review at the end, and a change you ask for there re-runs the affected phases. A deck whose spec you reject at that point is rebuilt.

---

## Gated vs Auto Mode

| | Gated (`go`) | Auto (`go auto`) |
|--|--------------|------------------|
| Ready phases | One at a time | Independent ones in parallel |
| Action outside the manifest | Phase is parked before it runs; reviewed once at the end | Same |
| On ⚠️ gap | Retries up the ladder, then Rabbit Hole Prevention | Same |
| On ❌ failure | Retries up the ladder, then Rabbit Hole Prevention; only a classifier-confirmed external block parks the phase (independent phases keep running) | Same |
| MCP phases | Parked unless named in a manifest line | Pre-approved with `approve MCP:` or a manifest line; otherwise parked |

Use `go auto` for familiar work you trust. Use `go` for new territory or anything touching production. Read the `## Manifest` first: it lists the pushes, deletes, downloads and spend the run may do without asking again.

---

## Resuming

```
/task-orchestrate resume
```

Lists the active tasks; pick one by ID. Use it after a closed session, a crash or a context compaction: the task file and the learning ledger hold the state. A task with `manifest_approved:` set continues without a new go. A task still `pending` or `awaiting_go` is re-presented and waits for `go`.

---

## When a phase is parked

A phase is parked when it needs an action or decision outside what you approved, or only when the block is a classifier-confirmed external one (a failure the agent can resolve follows the retry ladder instead). Every phase that does not depend on it keeps running. The task is `needs_human` and not archived until you answer the review at the end:

`⏸ retry · skip · replan · abort · instruct · approve`

- **retry** — re-run the phase as-is
- **skip** — mark it failed and continue
- **replan** — revise the remaining phases
- **abort** — archive and stop
- **instruct** — give a correction, then re-run
- **approve** — add the parked action to the manifest, then re-run the phase

---

## Several tasks in one project

Tasks in the same directory share `project.md`. When one completes it appends durable findings to `## Shared Context` (architecture decisions, API behaviour, constraints, conventions, known failure modes), and the next task's planning reads them first. Task-specific history belongs in `orchestrate-history/`, not there.

---

## File Reference

| File | Purpose |
|------|---------|
| `.orchestrate/project.md` | Shared context + task registry |
| `.orchestrate/tasks/{ID}.md` | Active task: phase plan and status |
| `.orchestrate/logs/{ID}-phase*.log` | Phase output |
| `.orchestrate/logs/{ID}-learned.md` | Learning ledger |
| `orchestrate-history/` | Archived completed task files |
| `orchestrate-history/MANIFEST.md` | One-line index of archived tasks |

```bash
grep -r "keyword" orchestrate-history/
```
