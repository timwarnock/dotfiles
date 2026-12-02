# Topics: the doc, the lifecycle, the scripts

A **topic** is one isolated body of work that needs its own conversation with the user. It
may take several PRs. Every topic is written up in one file in the grid home:
`thoughts/topic-<name>.md`.

## The name

24 characters at most — letters, digits, `.`, `_` and `-`, not starting with `-` or `.`. It
is the file name and the status-line badge, so make it say what the work is (e.g.
`luxos-normal-mode`, `zone-solver`).

## The doc

```markdown
<one-line summary — the first line; every listing shows it>

## What and why
What the user wants and why, in plain words.

## Definition of done
What has to be true for the user to call this done — usually the PRs that must merge.
It guides the work; only the user decides the topic is done.

## Context
Absolute paths to the plan, research and code this topic rests on, and what to read in
each. Point; never copy or summarize them here.

## In flight
Kept current by whoever holds the topic, forward-looking only: open PRs and their
worktrees, the next step, open questions. Delete what is done.
```

Whoever writes the topic up (the manager assigning it, a worker asking for a split, a worker
starting a one-off) writes the first three sections; the holder keeps "In flight" current.

## Lifecycle

- **waiting** — the doc exists and nobody holds it (written up by the manager, or by a worker
  asking for a split; or unassigned).
- **held** — one member holds it: **assigned** (green badge) when the manager assigned it
  (`assign-topic.sh`) or took it itself (`start-topic.sh` in pane 0), or a **one-off** (red
  badge) when the user started it directly with a worker (`start-topic.sh` in that
  worker's pane). A member holds at most one topic.
- **finished** — the user said it is done and the holder ran `finish-topic.sh`: the doc and
  the holder's result move into the archive, out of the open topics.
- **dropped** — a waiting topic the user decided not to work (a split that was not separate
  after all): the manager archives it with `drop-topic.sh`.

## Browsing

```sh
sh ~/.claude/skills/team/scripts/topic/list-topics.sh            # held and waiting
sh ~/.claude/skills/team/scripts/topic/list-topics.sh archive    # finished, newest first
sh ~/.claude/skills/team/scripts/topic/show-topic.sh <name|id>   # one topic in full
```

Never read `thoughts/.team/` directly; these scripts are the only way in.
