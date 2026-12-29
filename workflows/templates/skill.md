---
name: skill
version: 5
description: Create a new skill from a brief - draft, test with fresh agents, an agent review, a final review of at least two rounds, then install and publish as you answer in the one end review
inputs: skill_name, brief, reference, output_dir, max_lines
mode: gated
---

## Goal
A new skill {skill_name}, written from {brief} with {reference} as its reference material, at @@HOME@@/apps/ai-toolbox/skills/{skill_name}/. It has passed four tests run by fresh agents, ended with a final review that had no comments, and has the owner's yes. It is installed and published only where the owner said yes.

## Rules
- Defaults: output_dir = @@HOME@@/apps/ai-console/tmp/{skill_name}/ ; max_lines = 150.
- Built from the sdd-update-specs and sdd-create-deck sessions of 2026-11-24 to 2026-11-26.
- final-review runs at least 2 rounds, each with a new fresh agent, even if round 1 returns no comments. The task format has no field for this, so the plan's acceptance criteria for final-review must say it in words: "at least 2 rounds, the last one with zero comments".
- Scratch files go under @@HOME@@/apps/ai-console/tmp/, never the system temp folder.
- The skill source holds `@@`-wrapped placeholders for this machine's paths, so tests and reviews use a filled copy at {output_dir}/filled. Whoever changes the skill source refreshes it right after with @@HOME@@/apps/ai-toolbox/fill.sh <skill folder> {output_dir}/filled. Reviewers only read it and never run commands.
- Never edit the reference material: report findings only.
- Install, add the CLAUDE.md pointer line, commit, push and merge are separate yes/no answers in human-review. They are asked in the end review. Act on each only if it got a yes; with no answer yet, park the step with `needs: owner answer to human-review`.
- Optional step field `manifest:` = the gated actions the step may take, by exact name (pushed branch, download, port, spend cap, deleted or overwritten path, spec file updated); omit it when there are none.
- Every gated action a step may take is listed in that step's `manifest:`; the plan's `## Manifest` collects them and the one "go" approves it; outside the manifest the phase is parked and the owner is asked once, when nothing else can run. A conditional manifest item keeps its condition; the manifest records that the go covers it.
- Never commit on main. Stage files by name. No compound shell commands.
- Out of scope: the full ai-toolbox sync.sh (it rewrites global files and refreshes every installed skill, replacing this skill's installed folder in full); changing any other skill.

## Steps

### brief [agent]
do: Read the brief and the reference material in full. Check that {skill_name} clashes with no installed skill (look in @@HOME@@/.claude/skills/ and @@HOME@@/apps/ai-toolbox/skills/). Questions the sources cannot answer are asked at Preflight, before the go: at most 5, one at a time, each with a recommendation (the ask-one-by-one skill). After the go, decide a non-critical one as a `decided:` line. Write the brief: purpose, trigger phrases, "do not use for" cases, inputs, steps, safety rules, the tests (see tests), and the line limit.
outputs: {output_dir}/{slug}.brief.md
done when: Every item of the brief is filled in and the name clashes with no installed skill.

### draft [agent]
do: Follow the skill-creator skill. Write SKILL.md in @@HOME@@/apps/ai-toolbox/skills/{skill_name}/ with a pushy description (trigger phrases and a "Do NOT use for" list), numbered steps that name the files they use, a safety section, and the reason behind each rule. Add scripts/ and assets/ only where a check or a template is needed. Give any check script a --selftest. ai-toolbox is a public repo: write the home folder and the GitLab host and user as the `@@`-wrapped placeholders the other skills use (see @@HOME@@/apps/ai-toolbox/fill.sh), and use $HOME in shell scripts. Do not install or sync anything in this step.
outputs: @@HOME@@/apps/ai-toolbox/skills/{skill_name}/SKILL.md, {output_dir}/filled/ (the filled copy, see Rules)
done when: SKILL.md is under {max_lines} lines, the filled copy exists and every file it names exists, and the self-test of any check script passes.

### tests [agent]
do: Tests run on the filled copy; fixes go in the source, then refresh the filled copy (see Rules). Run four tests with fresh agents, each on copies of the material in {output_dir}. (1) The self-test, and one run of the skill on real reference material: report findings, never edit the reference. (2) A made-up topic, end to end, stopping at each approval gate. (3) A request the skill must refuse. (4) An input with no source, which must be left out and listed. Fix every gap found in SKILL.md and rerun the test that exposed it.
manifest: edit the skill folder {output_dir} or ai-toolbox skills/{skill_name} (as the step names it): @@HOME@@/apps/ai-toolbox/skills/{skill_name}/ and {output_dir}/filled
outputs: {output_dir}/{slug}.tests.md
done when: Each test is recorded as pass or fail, and every gap is fixed or listed.

### agent-review [agent-review]
reads: draft, tests
review: Judge the filled copy of SKILL.md, not the source with placeholders (see Rules). Can an agent follow SKILL.md without guessing? Is there a rule with no exemption, a term that is not defined, a contradiction between two steps, or a file the skill names that does not exist?
manifest: edit the skill folder {output_dir} or ai-toolbox skills/{skill_name} (as the step names it): @@HOME@@/apps/ai-toolbox/skills/{skill_name}/ and {output_dir}/filled
until: no comments
max_rounds: 3

### human-review [human]
reads: draft, tests
review: Asked in the end review. Comments on the steps, the wording and the limits? Four separate yes or no answers: install the skill into @@HOME@@/.claude/skills/? Add a pointer line to the project CLAUDE.md? Commit and push to ai-toolbox on a branch? Merge to main?

### final-review [agent-review]
reads: draft, human-review comments
review: The agent-review questions, plus: is every human-review comment fixed?
manifest: edit the skill folder {output_dir} or ai-toolbox skills/{skill_name} (as the step names it): @@HOME@@/apps/ai-toolbox/skills/{skill_name}/ and {output_dir}/filled
until: no comments
max_rounds: 4

### install [agent]
do: With no human-review answer yet, park with `needs: owner answer to human-review`. Act only if human-review said yes to installing. If the target folder @@HOME@@/.claude/skills/{skill_name} already exists, park the phase with `needs: owner approval to overwrite`, unless the action is in the manifest; after a yes (or when the manifest covers it), move the old folder to @@HOME@@/apps/ai-console/tmp/skill-backups/{skill_name}-<UTC date> (outside the skills folder, so it is not loaded as a second skill). Install with @@HOME@@/apps/ai-toolbox/fill.sh <skill folder> @@HOME@@/.claude/skills/{skill_name}: it copies the folder without __pycache__ and old SKILL-v*.md files, with every file filled in. Do not run the full ai-toolbox sync.sh. Run the self-test from the installed copy. Add the CLAUDE.md pointer line only if human-review said yes, and back CLAUDE.md up first.
manifest: overwrite @@HOME@@/.claude/skills/{skill_name} (only if it exists and human-review said yes to installing), mv @@HOME@@/.claude/skills/{skill_name} to @@HOME@@/apps/ai-console/tmp/skill-backups/{skill_name}-<UTC date> (only if it exists and human-review said yes to installing), overwrite @@HOME@@/.claude/CLAUDE.md (only if human-review said yes to the pointer line)
outputs: @@HOME@@/.claude/skills/{skill_name}/, and @@HOME@@/apps/ai-console/tmp/skill-backups/{skill_name}-<UTC date>/ when an old folder was moved
done when: The self-test passes from the installed copy, or human-review said not to install.

### publish [agent]
do: With no human-review answer yet, park with `needs: owner answer to human-review`. Act only if human-review said yes to committing and pushing. In @@HOME@@/apps/ai-toolbox create the branch feat/{skill_name} from main. Stage only the skill's real files by name (not __pycache__, old SKILL-v*.md files or other untracked files). ai-toolbox is public: run @@HOME@@/apps/ai-toolbox/leak-check.sh @@HOME@@/apps/ai-toolbox/skills/{skill_name} and stop if it finds this machine's real values: replace them with the placeholders, stage those files again, refresh the filled copy, and rerun leak-check until it says clean. Commit only after a clean run on what is staged. Commit with the attribution lines of the session, then push the branch to origin. Merge into main and push main only if human-review said yes to merging.
manifest: push feat/{skill_name} (only if human-review said yes to committing and pushing), push main (only if human-review said yes to merging)
outputs: branch feat/{skill_name} on origin
done when: The branch is pushed (and main too, if approved), or human-review said not to publish.
