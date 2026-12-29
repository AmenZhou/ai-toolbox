---
name: deck
version: 8
description: Build or update a slide deck from sources - spec, slides, a plain-language refine pass, agent review and a final agent review until no comments; you review the spec and the deck once, at the end
inputs: topic, sources, output_dir, audience, existing_deck (optional: the path of a deck to update; leave empty for a new deck)
mode: auto
---

<!-- v6 (2026-12-08, owner: "Yes, fix and report"): accuracy-only fixes need no yes and are listed at each owner gate; the round limit may close on accuracy-only comments; the two owner questions start with [owner-gate]. -->
<!-- v8 (2026-12-29, owner: "Up front or at end"): spec approval and human review moved to the end review; a rejected spec means reworking the deck. -->

## Goal
A deck about {topic} for {audience}, at {output_dir}/{slug}.html, built from a spec ({output_dir}/{slug}.spec.md) and drawn only from {sources}. It ends with no open review comments, and the owner approves the spec and deck in the end review. If {existing_deck} is given, that deck and its spec are updated in place and {output_dir}/{slug}.html is not created.

## Rules
- Use the sdd-create-deck skill (the spec-driven deck skill) for every deck step: invoke it with the Skill tool (/sdd-create-deck). It is installed at @@HOME@@/.claude/skills/sdd-create-deck/ (source: @@HOME@@/apps/ai-toolbox/skills/sdd-create-deck/); its deck template, spec template and check script are in that folder. Never edit the reference deck it points to.
- Every fix after a review comment uses its update mode: change the spec first, back up both files, give a changed slide a new data-edit-key, rerun the check with --before, and look at every changed slide. Skip that mode's "show the changes and edit after a yes": the go covers it for fixes to review comments, and the next rule says which changes still wait.
- An accuracy-only fix (a change that makes the file match a named source file, quotes that source in its log line, and adds no claim or number that is not in that source; with no source, it is not accuracy-only) is applied without a yes and logged as an `accuracy fix:` line under `### Accuracy fixes (agent, not owner decisions)` in the spec. A change to key points, storyline, claims or scope still needs the owner's yes: before the spec is approved it is part of what the end review shows; after that it parks the phase.
- Every number on a slide comes from the spec's numbers of record, and each of those has a source. A proposal never reads as a decision.
- Counts and IDs only: no URL, host name, person's name, address or private data from the sources appears on a slide or in the spec. Before every review step, run the project's leak check script if it has one; otherwise grep the deck and spec for URLs, email addresses and host names. Any hit is fixed before the review starts.
- final-review runs at least 2 rounds, each with a new fresh agent, even if round 1 returns no comments. The task format has no field for this, so the plan's acceptance criteria for final-review must say it in words: "at least 2 rounds, the last one with zero comments, or, when max_rounds was reached, only accuracy-only comments that were all fixed and logged".
- The round limit is the only exception: when max_rounds is reached and the final round's comments are all accuracy-only (all fixed and logged), the phase closes. Every earlier round keeps "fix, then a fresh round". Any other leftover uses `needs:`.
- Optional step field `manifest:` = the gated actions the step may take, by exact name (pushed branch, download, port, spend cap, deleted or overwritten path, spec file updated); omit it when there are none. The spec step has one, for an existing deck.
- Every gated action a step may take is listed in that step's `manifest:`; the plan's `## Manifest` collects them and the one "go" approves it; outside the manifest the phase is parked and the owner is asked once, when nothing else can run. A conditional manifest item keeps its condition; the manifest records that the go covers it.
- Out of scope: publishing, committing or pushing the deck; editing the sources.

## Steps

### spec [agent]
do: Invoke /sdd-create-deck. If {existing_deck} is given, use its update mode: read the deck and its spec, back up both files (copy, never overwrite a backup), and change the spec first without waiting for a yes; spec-approval shows the owner that change in the end review. Read every source in full. Write the deck spec following its Step 1 (the spec template is in its assets folder), but skip its "stop and wait for a yes": spec-approval asks it in the end review.
manifest: edit existing_deck and its spec (only if existing_deck is given)
outputs: {output_dir}/{slug}.spec.md
done when: Every key point names the source that proves it; every number has a source; the sdd-create-deck spec-only check passes.

### spec-approval [human]
reads: spec
review: Are these the right key points and storyline? Asked in the end review; a no means reworking the spec and slides. List the accuracy fixes with it.

### slides [agent]
do: Leave the spec's status as it is (set it to approved only when the end review says yes to spec-approval). Invoke /sdd-create-deck and build the deck following its Steps 2 and 3 (copy its template.html, run its check_deck.py with --spec and look at every slide). If {existing_deck} is given, apply the spec change to that deck with exact edits instead, give every changed slide a new data-edit-key, and run check_deck.py with --before the backup.
outputs: {output_dir}/{slug}.html, or {existing_deck} edited in place if given
done when: Every slide in the spec storyline exists; every number on a slide is in the spec; the check script passes and every slide was looked at.

### refine [agent]
do: Follow the rephrase-for-human skill on the words of every slide: lead with the finding, use plain words and short sentences, explain a term at first use, and strip internal detail (tool names, IDs, file paths, jargon). Change wording only, never a number, a date, a decision, a Built / Not built / Proposed / Decided / Open label or an appendix link. Back the deck up first (copy, never overwrite a backup). Give every slide whose editable text changed a new data-edit-key. If a wording rule in the spec changes, update the spec too.
outputs: {output_dir}/{slug}.html, or {existing_deck} edited in place if given
done when: The sdd-create-deck check passes with --before the backup; every number on every slide still matches the spec; every changed slide was looked at on screen; no slide makes a claim it did not make before.

### agent-review [agent-review]
reads: spec, slides
review: Can a busy reader who was not in the project follow it? Is any claim stronger than its proof? Does any slide disagree with the spec?
until: no comments
max_rounds: 3

### human-review [human]
reads: spec, slides
review: Comments on the story, the wording and the look? Asked in the end review, together with spec-approval; list the accuracy fixes.

### final-review [agent-review]
reads: spec, slides, human-review comments
review: The agent-review questions, plus: is every human-review comment fixed?
until: no comments
max_rounds: 3
