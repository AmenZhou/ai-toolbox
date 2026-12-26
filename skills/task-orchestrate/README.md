# task-orchestrate

A unified project orchestrator for Claude Code. Break any task into structured phases, keep a shared control plane across all work in a project, and let the built-in watchdog keep things moving automatically.

---

## What it does

- **Decomposes** your task into 2–6 phases and routes each to the right sub-skill or runs it inline
- **Keeps shared context** in `.orchestrate/project.md` — every task in a project shares the same state
- **Runs a watchdog** (`tend` mode) via a background launchd job that drains the inbox, advances stalled tasks, and notifies when human input is needed
- **Gates or auto-runs** — one `go` approves the plan and its manifest of gated actions; outside the manifest the phase is parked and the owner is asked once, when nothing else can run: the review at the end, after Completion has run for the finished work. Nothing else asks in the middle except the go, the Permission Check and the pre-go critical questions

---

## Invocation modes

| Input | What happens |
|-------|-------------|
| `tend` | Watchdog cycle: drain inbox, advance stalled tasks, send notifications |
| `status` | Health snapshot: background job, lock age, heartbeat, registry counts |
| `resume` | List active tasks and pick one to continue |
| `enqueue <description>` | Drop a task into `.orchestrate/inbox/` for later background processing |
| Any other text | Plan and execute a new task |
| *(empty)* | Show registry status if a project exists; otherwise ask for a task |

---

## Project state layout

All state lives under `.orchestrate/` in your working directory:

```
.orchestrate/
  project.md          # shared context + task registry
  tasks/              # per-task phase files
  inbox/              # drop-zone: a .md file here = a task to pick up
  logs/
    heartbeat.log     # one line per tend cycle
```

---

## Interaction model

After a plan is presented:

| Reply | Effect |
|-------|--------|
| `go` | Approve the plan and its manifest, then run it (outside the manifest the phase is parked and the owner is asked once, when nothing else can run) |
| `go auto` | Run all remaining phases without gates |
| *(describe a change)* | Revise the plan, then re-present |
| `abort` | Stop immediately |

On phase failure:

| Reply | Effect |
|-------|--------|
| `retry` | Re-run the failed phase |
| `skip` | Skip it and continue |
| `replan` | Revise remaining phases |
| `approve` | Add the parked action to the manifest, then retry the phase |
| `abort` | Stop |

---

## Background watchdog setup (macOS)

Install a launchd job to run `tend` every 30 minutes:

```bash
PROJECT_DIR="$HOME/apps/my-project"  # adjust to your project root
bash skills/task-orchestrate/bin/install-launchd.sh
```

Switch between `cursor-agent` and `claude` by editing `.orchestrate/agent.conf` (`RUNNER=cursor` or `RUNNER=claude`). No plist reload needed.

After this, the watchdog runs permanently in the background — no loop to start or maintain.

---

## Example session

```
/task-orchestrate add rate limiting to all API endpoints and write tests

# Claude decomposes into phases and presents a plan
# You reply:

go auto

# All phases run — research, implementation, tests, PR — unattended
```

Enqueueing work for later:

```
/task-orchestrate enqueue update the API docs for the new rate limiting headers
```

That drops a file in `.orchestrate/inbox/`. The next `tend` cycle picks it up automatically.

---

## Monitor web UI

A zero-dependency Node.js dashboard ships in `monitor/`:

```bash
# Start from your project root (where .orchestrate/ lives)
node /path/to/skills/task-orchestrate/monitor/server.js
# → http://localhost:7842
```

**Active Tasks tab** — live registry with status badges, phase progress, expandable task file detail, and per-phase log viewer. Auto-refreshes every 15 seconds.

**History tab** — searchable list of all archived runs from `orchestrate-history/`, expandable to full archive content.

---

## Logs

All runtime output is written to `.orchestrate/logs/`:

| File | Contents |
|------|----------|
| `heartbeat.log` | One line per tend cycle; inbox drain entries |
| `{ID}-phase{N}.log` | Full PHASE OUTPUT block for each phase |
| `{ID}-verify.log` | Auto-verification run output (file checks + test runner) |
| `{ID}-tend.log` | Full execution log for inbox-driven (background) tasks |

---

## Tests

From the ai-console project root (where `.orchestrate/` lives):

```bash
make test
# or: bash .orchestrate/tests/run-tests.sh
```

Suites covered:

| Suite | File | What it checks |
|-------|------|----------------|
| Control plane | `test-task-orchestrate.sh` | `.orchestrate/` layout, SKILL.md invariants, launchd wrapper + agent.conf |
| Tend go auto | `test-tend-auto.sh` | `com.orchestrate.tend` plist, inbox pre-flight, heartbeat writability |
| Run-job dispatch | `test-run-job.sh` | Mock cursor/claude — verifies `RUNNER=cursor\|claude` dispatch args |
| Monitor | `monitor/tests/server.test.js` | Dashboard API routes |
| Launch agent | `test-launch-agent.js` | Tend plist binary path and launchd registration |

---

## Files in this directory

| File | Purpose |
|------|---------|
| `SKILL.md` | Full skill instructions loaded by Claude Code |
| `GUIDE.md` | Use cases, examples, and setup walkthrough |
| `README.md` | This overview |
| `monitor/server.js` | Zero-dependency Node.js monitor server |
| `monitor/index.html` | Single-file dark-themed web UI |
