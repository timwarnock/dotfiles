# Procedure: superplan (deep design through questioning)

Superplanning turns a fuzzy body of work into a durable design document before
any work is cut. You do it by interviewing the user relentlessly — one question
at a time — until you and the user share a full understanding of the design. The
output is `thoughts/plan-<subject>.md` in the ticket worktree: the design, never the
topic breakdown.

Trigger: the user says "superplan `<subject>`."

**Either role.** The manager superplans an epic; whoever holds a topic superplans
it when its design is fuzzy. This is **not** `EnterPlanMode` (you never enter
plan mode) — it is a procedure that ends in a written file.

## The questioning engine

Walk the design tree branch by branch, resolving each dependency before the
things that rest on it. For every question:

1. **One question at a time.** Ask it, give your own **recommended answer**, and
   wait. Each answer can reshape every question that follows, so never batch
   them into a list.
2. **Explore before you ask.** If a question can be answered by reading the
   code, read it — delegate a read-only `Explore` task to a subagent instead of
   spending the user's attention on what the codebase can already tell you.
3. **Challenge fuzzy terms.** When a word is vague or overloaded, stop and pin
   it down: propose a single canonical term and confirm it. Imprecise language
   now becomes an imprecise design later.
4. **Surface code-reality gaps.** When the user states how something works,
   check that the code agrees. If it contradicts, surface it. For example:
   > "You just said `watch_only` in the config takes priority, but the code has
   > a `watch_only` override from `/v3/curtailment` that takes priority over the
   > config — which is right?"
5. **Be heavy on edge cases.** Invent concrete scenarios specific to *this*
   design and force the user to be precise about each boundary. There is no
   checklist — a fixed taxonomy would only bias you toward the same few cases.
   Probe whatever this design can actually get wrong.

Stop when the user confirms you share a full understanding — not before.

## Keep the plan focused

When a branch of the interview turns into a separate subject, it is a second
topic: ask the user whether to split it off (your role doc says how), or, when
it lies outside the epic, whether to hand it off
(`~/.claude/skills/team/references/procedures/hand-off.md`). The plan holds this
design only.

## Output: `thoughts/plan-<subject>.md`

A durable design document — no topic breakdown (that is
`~/.claude/skills/team/references/procedures/topic-breakdown.md`, run later).
Structure:

- **Goal** — what this is for, in plain terms.
- **Glossary** — the canonical terms pinned down during the interview.
- **Decisions** — each as: the decision · its rationale · the alternatives
  rejected.
- **Edge cases** — each scenario you probed, with its agreed handling.
- **Open / risks** — what is unresolved or risky, carried forward honestly.

The plan persists and is edited when the design shifts. It is the input to the
topic breakdown, never a substitute for it. Point topic docs at it by absolute
path.
