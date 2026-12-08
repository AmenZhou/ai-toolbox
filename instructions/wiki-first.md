## Wiki-First Research Protocol

When a question cannot be answered by reading code, docs, or config in the current context, follow a hierarchical lookup sequence before deciding how to investigate:

1. **Check the wiki** — run `wiki-query` or look up existing knowledge
2. **Check project memory** — read `memory/*.md` and session context
3. **Check CLAUDE.md** — read project config and instructions
4. **Route investigation** — use the decision tree below to choose the right path

### Investigation Routing: Choosing the Right Path

After the four lookups above fail to answer the question, choose your investigation path based on complexity, urgency, and confidence needs.

#### Quick Decision Checklist

- **Complex question requiring cross-file patterns or root-cause analysis?** → Invoke `grounded-investigate`
- **Simple question with clear answer in 1–2 files + time-urgent (<1min)?** → Lightweight investigation (grep/read)
- **Conceptual question about general knowledge?** → Direct LLM response
- **Requires human judgment or missing context?** → Ask the user

#### Decision Matrix

| Question Type | Complexity | Path | Cost | Latency |
|---|---|---|---|---|
| "How does X work?" (cross-file) | High | grounded-investigate | ~8k tokens | 60–90s |
| "Where is X located?" | Low | lightweight | ~200 tokens | <5s |
| "What's the difference between X and Y?" | Low | direct LLM | ~300 tokens | <2s |
| "Should we do X or Y?" | N/A | ask user | 0 tokens | hours–days |

#### When to Invoke Grounded-Investigate

Use `grounded-investigate` when:

1. **Cross-file patterns** — Question requires reading ≥3 related files
2. **Root-cause analysis** — Tracing why something failed
3. **Ambiguity resolution** — Competing interpretations need code evidence
4. **Architectural understanding** — Understanding system-wide behavior
5. **High-confidence need** — Safety-critical or high-reuse-value questions
6. **Time available** — Can spend 1–2 minutes on research

**Examples:**
- "What's the full task lifecycle from inbox staging to completion?"
- "Why do tend-lock deadlocks happen?"
- "How do permission hooks interact with task execution?"
- "When should I use inbox/ vs inbox/gated/ for new tasks?" (ambiguity with safety implications)

#### When NOT to Invoke Grounded-Investigate

Don't use it when:

1. **Simple fact lookup** — Question has a clear answer in ≤2 files
2. **Time-critical** — Need answer in <1 minute
3. **Conceptual** — Question is about general knowledge, not this codebase
4. **Design decision** — Requires human judgment, not research
5. **Token budget tight** — Can't afford 5k+ tokens for this question

#### Trade-Off: Grounded-Investigate vs. Asking the User

| Dimension | Grounded-Investigate | Ask User |
|---|---|---|
| Latency | 60–90 seconds | Hours to days (user availability) |
| Cost | ~8k tokens | 0 tokens (user's time) |
| Confidence | High (evidence-based) | Very high (authoritative) |
| Coverage | Wide (cross-file search) | Perfect (for that user) |
| Autonomy | Fully autonomous | Requires human input |
| Best for | Technical deep-dives, root-cause analysis | Design decisions, business logic, missing context |

## Self-Answer Before Asking

Ask the owner only when you cannot find the answer yourself and the question is critical. This applies to one or more questions, not only to two or more.

Look the answer up first. Lookup order: conversation, task file, specs, owner-answers log, memory, wiki, code.

The owner-answers log is `@@HOME@@/apps/ai-console/logs/owner-answers.jsonl`. Search it with Grep on key terms, and prefer lines with the same cwd. A hit is evidence of a past one-off choice, not a standing rule.

A question is critical only if only the owner can decide it, or a wrong guess is costly or hard to undo, or the answers lead to very different work. Everything else you settle yourself.

When you self-answer, act on it and list `decided: X (source: Y)` in your next report so the owner can overrule it.

Every question to the owner goes through `AskUserQuestion`, never as plain text at the end of a reply, except when `AskUserQuestion` is unavailable (headless). The plain-text "say go" stop of a task plan is a status line: the go-gate stop is a status line, not a question.

The marker rule: a question the owner must see starts with `[owner-gate]`: go or approval, delete or clean-up, push, publish or share, money, privacy, a template `[human]` step, a decision the owner said they want to make, and interview mode. Use `[owner-gate]` only for go, destructive (delete, clean-up), publish/push/share, money, privacy, a template `[human]` step, a decision the owner said they want to make, and interview mode. The closing proceed question of `ask-one-by-one` counts as go.

Never self-answer a question about go, approval, owner review, delete or overwrite, push, publish, share, deploy, money or privacy: ask again with `[owner-gate]`. The same goes for a decision the owner said they want to make, an interview question and a template human step.

The gate hook `ask-gate.sh` denies the first non-critical question once; ask again with the same header, or start the question with `Checked:` and what you checked.

The answers are logged, so never paste secrets into answers.
