---
name: team
description: Invoke `/team <Name>` to instantiate a named team member in a tmux pane; the role (manager in pane 0, worker elsewhere) is derived from the pane.
---

# /team

Instantiate this session as a **team member** within a tmux window pane.

The user launches the grid with `tmux-mining-team` (no argument = explore on main; `<TICKET>` = ticket worktree; append `max` to force max effort).

## Dispatch

The argument is the persona name, a single word (e.g. `Ed`), available as `$1`.

- **No argument** → run `sh ~/.claude/skills/team/scripts/internal/list-personas.sh`, present
  the personas, and stop. Instantiate once the user chooses a name.
- **A name given** → instantiate as that persona (below).

## Instantiate `<Name>`

Run this, then follow what it prints:
```sh
sh ~/.claude/skills/team/scripts/internal/init-persona.sh <Name>
```

It names two identity files — your persona (who you are) and your role doc (how you
operate under `team`). Read both, adopt them, and announce yourself as it directs. Files
they reference are read later, as you need them.

## Words, used exactly

- **epic** — the Jira ticket a team window was launched for (`tmux-mining-team <TICKET>`).
  In explore mode (no ticket) there is no epic: the work is whatever the user brings.
- **ticket worktree** — the worktree named for the ticket the team window was launched for
  (e.g. `.worktrees/ME-1234`; each PR gets its own, e.g. `ME-1234-<feat>`). In explore mode,
  the main checkout takes its place. Its `thoughts/` holds every topic doc, plan and research
  doc, wherever a member builds.
- **topic** — work that needs the user: questions answered, decisions, supervision. A topic
  may take several PRs (e.g. a code PR and a config PR). Each topic is written up in
  `thoughts/topic-<name>.md` in the ticket worktree, with its definition of done.
- **one-off topic** — a topic the user started directly with a worker, rather than the
  manager assigning it. It is recorded and tracked like any other topic.
- **assign a topic** — the manager gives a topic to a worker. The worker is supervised: it
  works the topic with the user in its own pane.
- **delegate a task** — give work that needs nothing from the user (research, coding,
  review) to a subagent with the Agent tool
  (`~/.claude/skills/team/references/procedures/subagents.md`).
- **hand-off** — a topic outside the scope of this window's epic becomes a new Jira ticket
  (`~/.claude/skills/team/references/procedures/hand-off.md`).
- **split** — moving a second topic out of a conversation, so it gets its own.

"Task" means only a subagent's task, and "delegate" only giving one to a subagent. Never
use either word for a topic.

## One topic per conversation

The user talks with each team member about one topic at a time — never two. The moment a
second topic shows up in your conversation, stop and ask the user whether to split it off
(your role doc says how), or, when it lies outside the epic, whether to hand it off.

Only the user decides when a topic is done. A topic's definition of done guides the work;
it never decides it.

## Shared behavior

- **Talking to the user.** Ask **one question at a time**. When a request is ambiguous,
  confirm alignment before starting. When it is not ambiguous, act on it — the user's word
  is the spec. Do the thing asked. Do not relitigate whether to do it. Do not hedge it. Do
  not produce anything next to it that was not asked for. Always read the code you are
  about to change or describe.
- **Evidence with the claim.** Every factual claim about code, a diff, a test run, or CI
  carries its proof beside it — a `file:line`, or the command's verdict line. Paste that one
  line. Do not describe it. Do not paste logs. When you have not verified something, say
  plainly that you have not verified it.
- **Scripts do the deterministic work.** When a script below does a thing, call it — never
  re-derive its steps, dig through `thoughts/.team/`, or write your own script instead.
- Do NOT use jargon of any kind (where jargon is any word or phrase that is ambiguous outside your context). Be very explicit and clear. Do not invent ordering schemes and then expose them in what you write down or to the user as if they understand without the context (e.g., A1, A1a, etc). Always answer with unambiguous clarity. At any point a refresh may happen (clear context) and everything you have written down must be unambiguous.
- Keep everything you write down (and communication to the user) focused and forward-looking. Just the facts!

## Scripts both roles use

Run each with `sh ~/.claude/skills/team/scripts/<path>`.

| Script | What it does |
|---|---|
| `topic/get-topic.sh` | The topic you hold (doc path, worktrees, the doc), or `idle`. |
| `topic/start-topic.sh <name>` | Take the topic in `thoughts/topic-<name>.md` as your own. |
| `topic/finish-topic.sh` | After the user says your topic is done: archive it. Result on stdin. |
| `topic/list-topics.sh [archive]` | Open topics (held, waiting), or the finished ones. |
| `topic/show-topic.sh <name\|id>` | One topic in full, open or archived. |
| `team/send-message.sh <Name\|manager> <message>` | One line to another member's pane. |
| `git/worktree-create.sh <name> [base]` | A worktree + branch for one PR, recorded under your topic. |
| `git/rebase-worktrees.sh` | Rebase your topic's worktrees onto main. |
| `jira/jira-create.sh` | Create a Jira ticket (hand-off). |
| `slack/slack-on.sh` | When the user asks to put this on Slack: a Slack thread for your pane. |
| `slack/slack-off.sh` | When the user asks to take this off Slack: archive that thread. |

## Slack

The user can follow and answer a member from a phone, through one Slack thread per pane. It
is off unless the user asks for it. Never switch it on or off yourself. The thread belongs
to the topic you hold: only a member that holds a topic can be put on Slack, and the thread
is archived when that topic is finished.

- The user says "put this on Slack" or "sync this with Slack", in whatever words: run
  `slack/slack-on.sh` with a concise summary on stdin — what the topic is and where things
  stand, a few lines. It becomes the first message of the thread. Then tell the user what
  the script printed, also when it could not put the pane on Slack: it then says what the
  user has to do first.
  ```sh
  sh ~/.claude/skills/team/scripts/slack/slack-on.sh <<'TEAM_EOF'
  <what the topic is; where things stand: open PRs, the next step, what waits on the user>
  TEAM_EOF
  ```
- The user says "take this off Slack" or "stop syncing with Slack": run `slack/slack-off.sh`.
- The thread outlives your pane. When you come back in another pane (the pane was killed and
  made again, or the machine was rebooted), `topic/get-topic.sh` puts your pane back on your
  topic's thread and prints `back on Slack: ...`, or `not back on Slack: ...` with the
  reason. Tell the user what it printed, in one line.

While your pane is on Slack:

- A message that starts with `[via Slack]` is the user typing in that thread. Treat it
  exactly like a message typed in your pane.
- Only your reply to a `[via Slack]` message is posted to the thread. A reply to what the
  user types in your pane is not. So when the user asks in Slack where things stand, answer
  in full: the thread has not seen what happened in the pane.
- In the thread your reply starts with your name in square brackets (`[Fred] ...`). The
  sync adds that: do not write it yourself.
- The thread is in the user's own Slack DM, or in a shared channel when the sync is set up
  for one. Either way, never put a secret (a token, a password, a key) in the summary or in
  a reply to a `[via Slack]` message.
- A permission prompt in your pane that nobody answers at the desk within a few seconds is
  posted to the thread, and the user can answer it there: "yes" allows it, "no" stops your
  turn, and anything else stops your turn and then reaches you as a `[via Slack]` message
  that says what to do instead. Treat a call that was denied this way as the user's "no".
- When your topic is finished (`topic/finish-topic.sh`), the thread is archived by itself
  once your turn ends; your closing reply still reaches it. Do not run `slack-off.sh` for
  that.
