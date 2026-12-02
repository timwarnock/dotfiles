#!/bin/sh
# orient.sh — the manager's boot script. Run once at startup. It detects the manager's MODE,
# lists the topics and the context docs, and tells the manager what that means.
#
# MODE (deterministic — a git test, never LLM judgment):
#   Implementation — inside a linked git worktree (a ticket worktree, or any throwaway). The
#                    manager already holds this epic: read its notes and continue; do not
#                    pull the sprint.
#   Explore        — everything else: the main checkout of a repo, OR not in a repo at all.
#                    Survey the work in flight (sprint + worktrees) and help the user pick
#                    the next move.
#   The test: in a work tree AND `git rev-parse --git-dir` differs from `--git-common-dir`
#   -> linked worktree -> Implementation; otherwise Explore (git-worktree(1)).
#
# Topics: the open ones (held and waiting, from list-topics.sh). When the manager itself
# holds a topic, its context was reset mid-topic: it recovers with get-topic.sh. Outside a
# team workspace (no thoughts/ here) there are no topics; the rest still prints.
#
# Data emitted for the manager to render, in Explore mode: the sprint rows
# (jira-sprint-tickets.sh) and worktree rows (get-worktrees.sh), both tab-separated
# KEY/STATUS/SUMMARY. Outside a repo there is no sprint and no worktrees; with the jira CLI
# absent the sprint is skipped and worktrees fall back to bare paths. Manager.
set -u

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prog=orient
if state=$(sh "$dir/../internal/state-dir.sh" 2>/dev/null); then
    team=1
    . "$dir/../internal/topics.sh"
else
    team=0
    internal="$dir/../internal"
    thoughts=$(dirname -- "$state")
fi

# ── Mode detection (deterministic) ───────────────────────────────────────────
mode=Explore
topdir=
if topdir=$(git rev-parse --show-toplevel 2>/dev/null); then
    in_repo=1
    if [ "$(git rev-parse --git-dir 2>/dev/null)" != "$(git rev-parse --git-common-dir 2>/dev/null)" ]; then
        mode=Implementation
    fi
else
    in_repo=0
fi

has_notes=0
for f in "$thoughts"/notes-*.md; do
    [ -e "$f" ] && { has_notes=1; break; }
done

printf '# orient — manager boot\n\n'
printf 'mode: %s\n' "$mode"

# ── Your own topic (a reset mid-topic) ───────────────────────────────────────
if [ "$team" = 1 ] && me=$(sh "$internal/whoami.sh" 2>/dev/null) && mine=$(topic_held_by "$me"); then
    printf '\n## You hold topic "%s"\n' "$mine"
    printf 'Your context was reset in the middle of it. Run get-topic.sh, read the topic doc,\n'
    printf 'and realign with the user before anything else.\n'
fi

# ── Mode guidance ────────────────────────────────────────────────────────────
if [ "$mode" = Implementation ]; then
    printf '\n## Implementation mode\n'
    printf 'You are inside a git worktree (%s) — you already hold this epic.\n' "$topdir"
    if [ "$has_notes" = 1 ]; then
        printf 'Read its notes (notes-*.md, below), then realign with the user on what is next.\n'
        printf 'Do not pull the sprint.\n'
    else
        printf 'This worktree has no ticket notes (no notes-*.md) — treat it as a throwaway or\n'
        printf 'proof of concept. Name the worktree path to the user; do not invent ticket context.\n'
    fi
else
    printf '\n## Explore mode\n'
    if [ "$in_repo" = 1 ]; then
        printf 'You are on the main checkout. Surface the work in flight and help the user pick\n'
        printf 'the next move — do not start from a blank slate. Render the sprint below as one\n'
        printf '`ticket / summary` table per distinct status, with the status as the table\n'
        printf 'heading, statuses in the To Do category before those in the In Progress category\n'
        printf '(commonly "To Do" then "In Progress"). Render the worktrees as one\n'
        printf '`ticket / status / summary` table. Never show bare keys or paths. The user —\n'
        printf 'never you — chooses: resume a ticket or start a new one, each opened in its own\n'
        printf 'window with tmux-mining-team <TICKET>, or work a small topic right here. A topic\n'
        printf 'here works like any other: its own worktree from origin/main, never the main\n'
        printf 'checkout itself.\n'
    else
        printf 'You are not in a git repo — there is no sprint and no worktrees. Showing any\n'
        printf 'topics and working docs in thoughts/ below.\n'
    fi
fi

# ── Topics ───────────────────────────────────────────────────────────────────
printf '\n## topics (render held and waiting as two short tables; finished ones: list-topics.sh archive)\n'
if [ "$team" = 1 ]; then
    sh "$dir/../topic/list-topics.sh"
else
    printf 'none — no thoughts/ here, so this is not a team workspace yet; no topics can be held\n'
fi

# ── Context docs in thoughts/ ────────────────────────────────────────────────
printf '\n## context docs (%s)\n' "$thoughts"
if [ -d "$thoughts" ]; then
    found=0
    for f in "$thoughts"/notes-*.md; do
        [ -e "$f" ] || continue
        found=1; printf 'read first\t%s\n' "$(basename -- "$f")"
    done
    for f in "$thoughts"/plan-*.md "$thoughts"/research-*.md; do
        [ -e "$f" ] || continue
        found=1; printf 'offer to read\t%s\n' "$(basename -- "$f")"
    done
    [ "$found" = 0 ] && printf 'none\n'
else
    printf 'none (no thoughts/ dir)\n'
    [ "$in_repo" = 1 ] && printf 'no thoughts/ — probably the wrong directory\n' >&2
fi

# ── Explore-mode data: sprint + worktrees (git repo only) ────────────────────
if [ "$mode" = Explore ] && [ "$in_repo" = 1 ]; then
    printf '\n## active sprint (render one ticket / summary table per status, To Do before In Progress)\n'
    if command -v jira >/dev/null 2>&1; then
        sh "$dir/../jira/jira-sprint-tickets.sh"
        printf '\n## worktrees (render as one ticket / status / summary table)\n'
        sh "$dir/../jira/get-worktrees.sh"
    else
        printf 'jira CLI not found — skipping sprint.\n'
        printf '\n## worktrees (paths only — jira CLI absent)\n'
        git worktree list
    fi
fi
