#!/bin/sh
# worktree-create.sh <name> [base-branch] — create a git worktree + branch for one PR, print
# its path, and record it under the topic you hold. Manager or worker. The repo comes from
# $TEAM_REPO in ~/.claude/.env (loaded via internal/load-env.sh) — never hardcoded.
# Usage:  sh worktree-create.sh <name> [base-branch]
#   <name>        worktree + branch name under "$TEAM_REPO/.worktrees/<name>". For ticket
#                 work use <TICKET>-<aspect> (e.g. ME-4100-config); for a spike, a name
#                 containing `spike`.
#   [base-branch] branch to fork from; defaults to origin/main. Pass one only for the rare
#                 stacked case (branch off another in-flight branch).
#
# Run it from the ticket worktree or any worktree of this team; it refuses anywhere
# else. It fetches origin first (fail-closed) so the branch forks from current code; it
# never touches the ticket worktree's branch — syncing that is the manager's sync-main.sh. The new
# worktree's thoughts/TEAM_HOME records the ticket worktree, so every team script run inside it
# resolves the same team state; topic docs, plans and research stay in the ticket worktree. A
# stacked worktree's thoughts/BASE records its base branch, so rebase-worktrees.sh leaves it
# for the user. Recording the worktree under your topic is what lets rebase-worktrees.sh find
# it after main moves; a member holding no topic creates an unrecorded worktree.
# STDOUT is the worktree path alone (everything else is stderr) so a caller can capture it.
set -u

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prog=worktree-create
. "$dir/../internal/topics.sh"
. "$internal/load-env.sh"

name=${1:-}
[ -n "$name" ] || { printf 'worktree-create.sh: usage: worktree-create.sh <name> [base-branch]\n' >&2; exit 2; }
base=${2:-origin/main}

repo=${TEAM_REPO:-}
[ -n "$repo" ] || { printf 'worktree-create.sh: TEAM_REPO unset in %s\n' "$TEAM_ENV_FILE" >&2; exit 1; }
[ -d "$repo" ] || { printf 'worktree-create.sh: TEAM_REPO is not a directory: %s\n' "$repo" >&2; exit 1; }

workdir="$repo/.worktrees/$name"
[ -e "$workdir" ] && { printf 'worktree-create.sh: already exists: %s\n' "$workdir" >&2; exit 1; }

git -C "$repo" fetch origin 1>&2 || {
    printf 'worktree-create.sh: git fetch failed — cannot confirm a current origin/main; retry when origin is reachable.\n' >&2
    exit 1
}

git -C "$repo" worktree add "$workdir" -b "$name" "$base" 1>&2 || exit 1

mkdir -p "$workdir/thoughts"
printf '%s\n' "$state" > "$workdir/thoughts/TEAM_HOME"
case $base in
    origin/main | main) ;;
    *) printf '%s\n' "$base" > "$workdir/thoughts/BASE" ;;
esac

if me=$(sh "$internal/whoami.sh" 2>/dev/null) && topic=$(topic_held_by "$me"); then
    printf '%s\n' "$name" >> "$state/topics/$topic/worktrees"
    printf 'worktree-create.sh: recorded %s under your topic "%s"\n' "$name" "$topic" >&2
fi

printf '%s\n' "$workdir"
