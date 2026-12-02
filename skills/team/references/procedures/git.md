# Git: worktrees, PRs, merges

Whoever holds a topic — worker or manager — owns its git: worktrees, branches, commits,
pushes, PRs and review replies. The manager also owns the grid home and the cleanup after
merges. Every worktree lands at `$TEAM_REPO/.worktrees/<name>` on its own branch `<name>`
(`$TEAM_REPO` comes from `~/.claude/.env`). Commit and PR conventions are the repo's own
`CLAUDE.md`; follow it.

## One worktree per PR

```sh
sh ~/.claude/skills/team/scripts/git/worktree-create.sh <name> [base-branch]
```

- **Name it for the PR.** Ticket work: `<TICKET>-<aspect>` (e.g. `ME-4100-config`). A spike:
  a subject name containing `spike` (e.g. `latency-spike`).
- **Explore mode has no epic ticket.** Before the first worktree of a topic there, ask the
  user whether to create a Jira ticket for it. If yes, create it with `jira-create.sh`
  (`~/.claude/skills/team/references/procedures/jira.md`), note the key in the topic doc, and
  name the worktree `<TICKET>-<aspect>`. If the user says no ticket, respect that: name the
  worktree for the work (e.g. `retry-typo-fix`) and never create a ticket for it.
- **Base branch is optional.** The branch forks from `origin/main` by default; pass a base
  branch only to stack on another in-flight branch.
- It fetches origin first, prints the new worktree's path, and records the worktree under
  the topic you hold — that record is how `rebase-worktrees.sh` finds it later. Build there.
- Run it from the grid home or any worktree of this team; it refuses outside a team
  workspace.
- A derived worktree's `thoughts/` holds only `TEAM_HOME`, the pointer back to the grid
  home (and `BASE`, for a stacked branch). Topic docs, plans and research all live in the
  grid home's `thoughts/`.

## PRs

- **Size.** A PR is as small as possible — as small as the change needs, never larger. +500
  added lines is the ceiling: anything over it is bloated by definition — take it to the
  user and discuss. Deletions do not count — `+300 -12000` is fine.
- **Before every push**, report the real count (`git diff --shortstat origin/main...HEAD`)
  and hold it against that ceiling.
- **Commits.** A small change is one commit. A commit has no size limit; the PR does. A PR
  holds more than one commit only for completely different things within it — e.g. changes
  in different projects of the monorepo, one commit each.
- **Amend, never stack.** To change code an earlier commit in the PR created — review
  fixes included — amend that commit: `git commit --amend` for the last commit; for an
  earlier one, `git commit --fixup=<commit>` then
  `GIT_SEQUENCE_EDITOR=: git rebase -i --autosquash origin/main` (non-interactive). Never add
  a new commit on top. Pushing amended commits to an open PR takes
  `git push --force-with-lease`, never `--force`.
- **Draft** is the user's call: mark a PR draft only when the user says to.
- A PR needs human reviewers (other than the user) to approve; once approved, the user
  merges.

## Merges

- **Your PR merged:** confirm with `gh pr view <number> --json state`, then tell the manager
  (`send-message.sh manager "PR #<number> (branch <branch>) merged"`). The manager is the
  one who cleans up.
- **The manager:** on a merge (from a worker, or the user), run `sync-main.sh`. It syncs the
  grid home with main, removes every merged worktree of this team (merges are confirmed
  through `gh`, so squash merges count), and messages every member holding a topic. It keeps
  any merged worktree with uncommitted changes, or with commits the PR did not merge, for
  the user to decide.
- **Main is synced:** run `rebase-worktrees.sh`. It rebases each of your topic's worktrees
  onto `origin/main`, skips any with uncommitted changes or stacked on another branch that
  still exists, and aborts on conflicts — resolve all of those with the user. It never pushes:
  pushing a rebased branch updates its PR, and that is the user's call.

## Spikes

A spike is throwaway exploration: name its branch with `spike` in it, skip tests, and say so
to the user. **Never turn a spike into a PR.** When the spike answers its question, build
the real thing on a normal branch. Tear the spike down by hand:

```sh
sh ~/.claude/skills/team/scripts/git/worktree-cleanup.sh <name> [branch]
```

Run it from outside the worktree (e.g. the grid home). It removes any virtualenv, the
worktree, and the branch — but keeps a branch that git sees as unmerged unless its tip is
exactly the head of a merged PR; delete that by hand only when the user means to discard the
work.

## The launcher — `tmux-mining-team` (user-run)

`tmux-mining-team <TICKET>` opens a tmux window with the agent grid on the ticket's worktree
(the grid home), creating the worktree when it does not exist yet and saving the ticket as
its starting context. With no ticket it opens the main checkout in explore mode. Append
`max` for max effort; `tmux-mining-team refresh` restarts the agent panes of the current
window. **The user runs it** — an agent runs it only when the user asks.
