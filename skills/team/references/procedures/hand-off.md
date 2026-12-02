# Procedure: hand-off (an out-of-scope topic becomes a Jira ticket)

A hand-off is for a body of work outside the scope of this window's epic — follow-up work,
or a separate problem found along the way. It does not belong in this window at all, so it
becomes its own Jira ticket. (A second topic that *is* inside the epic is a split, not a
hand-off — see your role doc.)

Either role hands off, and only after the user agrees to it.

## Write the ticket

The ticket description is the whole hand-off: when the user later runs
`tmux-mining-team <KEY>`, the launcher saves the ticket as the new window's starting
context. Whatever is not in the description is lost to that window. Write it so a fresh
session can start without re-deriving anything:

- **What and why** — the work, in plain words, and why it matters.
- **What we know** — findings so far: relevant code as `file:line`, data, links, decisions
  already reached.
- **Open questions** — what is unresolved, what to dig into first.
- **Where it came from** — this epic's key, and any PR that relates.

Show the user the summary line and the description, and create it once the user agrees:

```sh
sh ~/.claude/skills/team/scripts/jira/jira-create.sh "<summary>" - <<'TEAM_EOF'
<the description>
TEAM_EOF
```

It prints `KEY<tab>URL`. Pass a third argument for an issue type other than Task (e.g.
`Bug`, `Story`).

## After

Tell the user the new ticket's key and URL, and that `tmux-mining-team <KEY>` opens a window
on it whenever they want. Run that yourself only if the user asks. Then remove the subject
from this conversation: it is no longer this window's work, and nothing about it goes into
a topic doc beyond, at most, the ticket key.
