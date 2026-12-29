# task-orchestrate

A unified project orchestrator for Claude Code. Break any task into structured phases, keep a shared control plane across all work in a project, and run it in the session after one go.

---

## What it does

- **Decomposes** your task into phases and routes each to a skill, an agent or inline work
- **Keeps shared context** in `.orchestrate/project.md`, so every task in a project shares it
- **Asks up front** — a preflight before the go collects questions, inputs, access, spend and gated actions
- **Runs without stopping** — one `go` approves the plan and its manifest of gated actions; outside the manifest the phase is parked and the owner is asked once, when nothing else can run: the review at the end, after Completion has run for the finished work

---

## Invocation modes

| Input | What happens |
|-------|-------------|
| `resume` | List active tasks and pick one to continue |
| Any other text | Plan a new task |
| *(empty)* | Show registry status if a project exists; otherwise ask for a task |

---

## Project state layout

```
.orchestrate/
  project.md          # shared context + task registry
  tasks/              # per-task phase files
  logs/               # phase, verify and learning-ledger logs
```

---

## Interaction model

After a plan is presented:

| Reply | Effect |
|-------|--------|
| `go` | Approve the plan and its manifest, then run it, one ready phase at a time |
| `go auto` | The same approval and gates; independent phases run in parallel |
| *(describe a change)* | Revise the plan, then re-present |
| `abort` | Stop |

In the review at the end, for a parked phase:

| Reply | Effect |
|-------|--------|
| `retry` | Re-run the phase |
| `skip` | Skip it |
| `replan` | Revise remaining phases |
| `approve` | Add the parked action to the manifest, then retry the phase |
| `abort` | Stop |

---

## Tests

```bash
bash skills/task-orchestrate/tests/test-task-orchestrate.sh
```

---

## Files in this directory

| File | Purpose |
|------|---------|
| `SKILL.md` | Full skill instructions loaded by Claude Code |
| `GUIDE.md` | Use cases and walkthrough |
| `README.md` | This overview |
| `tests/` | Wording tests for the skill |
