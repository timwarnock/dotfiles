#!/bin/sh
# rebase-worktrees.sh — rebase every worktree recorded under the topic you hold onto a fresh
# origin/main. Worker (and the manager, for its own topic; sync-main.sh runs it for you).
# Run it when the manager says main is synced.
#
# Per worktree, one report line:
#   rebased / already up to date
#   skipped — uncommitted changes (commit them, then run this again)
#   skipped — stacked on another branch that still exists (rebase it with the user)
# A worktree is stacked when its open PR's base is not main (per gh), or when it was created
# on another branch (thoughts/BASE, written by worktree-create.sh) and that branch still
# exists locally. Once that base branch is cleaned up after its merge, the worktree is
# rebased onto origin/main like any other.
#   conflicts — the rebase was aborted and the branch left as it was (resolve with the user)
# A rebased branch that was already pushed now differs from its PR: the report says so, and
# pushing it (git push --force-with-lease) is the user's call. Nothing is pushed here.
# Exits 0 when every worktree is current, 1 when any was skipped or hit conflicts.
set -u

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prog=rebase-worktrees
. "$dir/../internal/topics.sh"
. "$internal/load-env.sh"

repo=${TEAM_REPO:-}
[ -n "$repo" ] || { printf 'rebase-worktrees.sh: TEAM_REPO unset in %s\n' "$TEAM_ENV_FILE" >&2; exit 1; }

me=$(sh "$internal/whoami.sh") || exit 1
topic=$(topic_held_by "$me") || { printf 'you hold no topic — nothing to rebase.\n'; exit 0; }
wl="$state/topics/$topic/worktrees"
[ -s "$wl" ] || { printf 'topic "%s" has no recorded worktrees — nothing to rebase.\n' "$topic"; exit 0; }

git -C "$repo" fetch origin 1>&2 || {
    printf 'rebase-worktrees.sh: git fetch failed — cannot confirm a current origin/main; retry when origin is reachable.\n' >&2
    exit 1
}

status=0
while IFS= read -r name <&3; do
    [ -n "$name" ] || continue
    path="$repo/.worktrees/$name"
    [ -d "$path" ] || { printf '%s: gone (already cleaned up)\n' "$name"; continue; }
    if [ -n "$(git -C "$path" status --porcelain 2>/dev/null)" ]; then
        printf '%s: skipped — uncommitted changes; commit them, then run this again\n' "$name"
        status=1
        continue
    fi
    branch=$(git -C "$path" symbolic-ref --short HEAD 2>/dev/null) || branch=$name
    stacked=$(cd -- "$path" && gh pr view "$branch" --json state,baseRefName \
        --jq 'select(.state == "OPEN") | .baseRefName' 2>/dev/null </dev/null)
    [ "$stacked" = main ] && stacked=""
    if [ -z "$stacked" ] && [ -s "$path/thoughts/BASE" ]; then
        recorded=$(head -n 1 "$path/thoughts/BASE")
        git -C "$repo" rev-parse --verify -q "refs/heads/$recorded" >/dev/null && stacked=$recorded
    fi
    if [ -n "$stacked" ]; then
        printf '%s: skipped — stacked on %s; rebase it with the user\n' "$name" "$stacked"
        status=1
        continue
    fi
    before=$(git -C "$path" rev-parse HEAD)
    if git -C "$path" rebase origin/main 1>&2 </dev/null; then
        if [ "$(git -C "$path" rev-parse HEAD)" = "$before" ]; then
            printf '%s: already up to date\n' "$name"
        elif git -C "$path" rev-parse --verify -q "refs/remotes/origin/$branch" >/dev/null; then
            printf '%s: rebased onto origin/main — its pushed copy (and PR) is now out of date; ask the user before pushing (git push --force-with-lease)\n' "$name"
        else
            printf '%s: rebased onto origin/main\n' "$name"
        fi
    else
        git -C "$path" rebase --abort 1>&2 2>/dev/null
        printf '%s: conflicts — rebase aborted, branch left as it was; resolve with the user\n' "$name"
        status=1
    fi
done 3< "$wl"
exit "$status"
