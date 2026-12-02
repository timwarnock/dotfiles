# Procedure: delegate tasks to subagents

Whoever holds a topic — worker or manager — owns it end to end. When the work is
heavy or parallelizable, **delegate tasks** to **subagents** (the Agent tool):
research, coding, review. A subagent is a disposable, unsupervised helper for
*your* topic, and you remain fully accountable for what it produces. (Giving a
whole topic to another supervised team member is *assigning* it — the manager's
job, never this.)

## Why the rules exist: supervised vs. unsupervised

- **You are supervised.** You run in a pane, can ask the **user** clarifying
  questions (one at a time), and the user supervises you. That is your value.
- **A subagent is unsupervised.** It cannot talk to the user, cannot clarify
  mid-task, runs to completion, and returns a single result. It knows only what
  you put in its prompt.
- So two rules follow: **resolve every ambiguity before you delegate** (a
  subagent can't ask), and **verify everything it returns** (you own its output
  as if you wrote it).

## When to delegate

Delegate tasks that are **voluminous or parallelizable AND fully specified**:
- Broad searches/reads across many files — "find every call site of X", "where
  is Y configured".
- A large volume of code to review — split the diff into chunks; each subagent
  reviews its chunk against a fixed rubric you supply.
- Independent, mechanical, unambiguous edits — known-pattern boilerplate,
  repetitive multi-file changes.
- Throwaway analysis you will verify — "summarize what this module does".

Rule of thumb: if the task has one correct outcome you can specify in a
paragraph, and there's enough of it to be worth the overhead, delegate it.
Otherwise do it yourself.

## What never leaves you

- **Anything ambiguous** — clarify with the user first; only then is it
  ready to delegate.
- **Judgment and decisions** — design choices, what to change, accepting or
  rejecting findings.
- **Anything needing the user** — a subagent can't ask; you can.
- **Integration and the result** — you assemble, verify, and own it. A
  subagent's output is never the deliverable on its own.
- **Whole-topic coherence** — you hold the full picture; each subagent sees only
  the fragment you handed it.

## Clarify before you delegate

1. **Read the topic doc.** If anything is not perfectly clear, ask the **user** —
   one question at a time — and fully align. **The user's direction overrides
   the topic doc.**
2. **Delegate only once the task is unambiguous.** If you can't write a
   self-contained brief for it, it isn't ready — clarify or do it yourself.
3. **The brief is self-contained.** Each subagent gets **only what you put in
   its prompt**: goal, exact scope, the rubric/acceptance criteria, and what to
   return. Never point it at a topic doc — give it what it needs.
   If the prompt doesn't say it, the subagent doesn't know it.

## Verify before you integrate

A subagent's report is a **lead, not a finding.** Verify against the real
artifacts, never the subagent's summary.

- **Code:** read the changed lines yourself; run the build and tests. "I made
  the change" is not evidence — the diff is.
- **Review tasks:** spot-check every claim against the source — confirm the
  cited `file:line` says what the subagent claims before you surface it. A
  subagent's false positive is still your false positive.
- **Searches:** treat results as pointers to confirm, not ground truth.
- **Surprises:** if output is ambiguous or unexpected, resolve it — delegate again
  with a tighter brief, do it yourself, or ask the user. Never integrate on a
  guess.

Only verified output ships.
