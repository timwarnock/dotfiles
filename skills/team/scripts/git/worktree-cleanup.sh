#!/bin/sh
# worktree-cleanup.sh <name> [branch] — tear down a git worktree and its branch (made by
# worktree-create.sh, the tmux-mining-team launcher, or a manual git worktree add). The manager's sync-main.sh runs it for every merged worktree; run it by
# hand only for a throwaway (a spike). The repo path comes from $TEAM_REPO in ~/.claude/.env.
#   <name>    the worktree under "$TEAM_REPO/.worktrees/<name>".
#   [branch]  branch to delete; defaults to <name>. Pass it when the worktree outlived
#             its original branch and now holds a follow-up branch.
# Order is load-bearing: virtualenvs (while the dir still exists) -> worktree -> branch.
# Run from OUTSIDE the target worktree (e.g. the ticket worktree).
#
# The branch is deleted with the safe `git branch -d`, which refuses an unmerged branch.
# A squash-merged branch also looks unmerged to git, so when -d refuses, gh is asked: only
# when the branch tip is exactly the head commit of a MERGED PR is it deleted with -D.
# Anything else is kept, and the script exits non-zero. The worktree is also dropped from any
# topic that recorded it. Refuses to run from inside the worktree it would remove.
set -u

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
# shellcheck source=/dev/null
. "$dir/../internal/load-env.sh"

name=${1:-}
[ -n "$name" ] || { printf 'worktree-cleanup.sh: usage: worktree-cleanup.sh <name> [branch]\n' >&2; exit 2; }
branch=${2:-$name}

repo=${TEAM_REPO:-}
[ -n "$repo" ] || { printf 'worktree-cleanup.sh: TEAM_REPO unset in %s\n' "$TEAM_ENV_FILE" >&2; exit 1; }
[ -d "$repo" ] || { printf 'worktree-cleanup.sh: TEAM_REPO is not a directory: %s\n' "$repo" >&2; exit 1; }

workdir="$repo/.worktrees/$name"

if [ -d "$workdir" ]; then
    case "$(pwd -P)/" in
        "$(CDPATH= cd -- "$workdir" && pwd -P)/"*)
            printf 'worktree-cleanup.sh: you are inside %s — run this from the ticket worktree.\n' "$workdir" >&2
            exit 1 ;;
    esac
fi

# 1. Remove language virtualenvs FIRST — while the worktree dir still exists, because a
#    venv's identity is derived from its directory path. Each ecosystem is an independent,
#    runtime-detected block; add a new ecosystem as a sibling block below, not by a rewrite.
if [ -d "$workdir" ]; then
    # poetry: a pyproject.toml (worktree root or one level down) declaring [tool.poetry].
    for pp in "$workdir"/pyproject.toml "$workdir"/*/pyproject.toml; do
        { [ -f "$pp" ] && grep -q '^\[tool\.poetry' "$pp"; } || continue
        pdir=$(dirname -- "$pp")
        if command -v poetry >/dev/null 2>&1; then
            printf 'worktree-cleanup.sh: poetry project at %s — removing virtualenvs\n' "$pdir" >&2
            ( cd -- "$pdir" && poetry env remove --all ) \
                || printf 'worktree-cleanup.sh: poetry env remove failed in %s (continuing)\n' "$pdir" >&2
        else
            printf 'worktree-cleanup.sh: poetry marker at %s but poetry not installed — skipping venv removal\n' "$pp" >&2
        fi
    done
fi

# 2. Remove the worktree (force: cleanup assumes possibly-uncommitted work).
git -C "$repo" worktree remove --force "$workdir" || exit 1

# 3. Drop it from any topic that recorded it, so rebase-worktrees.sh stops looking for it.
#    Best effort: outside the ticket worktree and its PR worktrees there are no topics to update.
if state=$(sh "$dir/../internal/state-dir.sh" 2>/dev/null); then
    for wl in "$state"/topics/*/worktrees; do
        [ -f "$wl" ] && grep -qxF "$name" "$wl" || continue
        grep -vxF "$name" "$wl" > "$wl.tmp"
        mv "$wl.tmp" "$wl"
    done
fi

# 4. Delete the branch: safe -d first; a squash-merged branch needs gh's word before -D —
#    and only when the branch tip is the very commit that PR merged, so nothing newer is lost.
git -C "$repo" branch -d "$branch" 2>/dev/null && exit 0
merged_head=$(cd -- "$repo" && gh pr list --head "$branch" --state merged --limit 1 \
    --json headRefOid --jq '.[0].headRefOid // empty' 2>/dev/null </dev/null)
tip=$(git -C "$repo" rev-parse --verify -q "refs/heads/$branch")
if [ -n "$merged_head" ] && [ "$tip" = "$merged_head" ]; then
    git -C "$repo" branch -D "$branch" >/dev/null && exit 0
fi
printf 'worktree-cleanup.sh: kept branch %s — git sees it as unmerged and no merged PR has its current tip. Delete it by hand only to discard the work.\n' \
    "$branch" >&2
exit 1
