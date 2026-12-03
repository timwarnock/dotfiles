#!/bin/sh
# sync-main.sh — run after a PR merges: bring the ticket worktree up to date with main, clean up
# every merged worktree of this team, and tell each member holding a topic to rebase.
# Manager. Takes no arguments; it finds everything itself.
#
#   1. git-sync-latest.sh: fetch, prune, fast-forward local main, rebase the ticket worktree's
#      branch onto origin/main. Failure stops everything (resolve it with the user).
#   2. Every worktree under $TEAM_REPO/.worktrees/ that belongs to this team (its
#      thoughts/TEAM_HOME names this home) and whose branch has a MERGED PR (per gh) is
#      removed with worktree-cleanup.sh — but only when the branch tip is exactly the head
#      commit that PR merged and nothing is uncommitted. Newer commits (unpushed work, or a
#      branch name reused after an old merged PR) or uncommitted changes keep it, reported
#      for the user to decide.
#   3. Every member holding a topic gets one message: main is synced, run
#      rebase-worktrees.sh. When you hold a topic yourself, this script rebases yours.
#
# It runs from the ticket worktree whatever directory it is started in, so it never removes the
# directory it stands in. STDOUT is a short report; git and cleanup chatter go to stderr.
set -u

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prog=sync-main
. "$dir/../internal/topics.sh"
. "$internal/load-env.sh"

repo=${TEAM_REPO:-}
[ -n "$repo" ] || { printf 'sync-main.sh: TEAM_REPO unset in %s\n' "$TEAM_ENV_FILE" >&2; exit 1; }
# git lists worktrees by their real path; compare against the same form.
repo=$(CDPATH= cd -- "$repo" && pwd -P) || { printf 'sync-main.sh: TEAM_REPO is not a directory: %s\n' "$TEAM_REPO" >&2; exit 1; }
cd -- "$(dirname -- "$thoughts")" || exit 1
tab=$(printf '\t')

# 1. Sync the ticket worktree with main.
sh "$dir/git-sync-latest.sh" || exit 1

# 2. Clean up this team's merged worktrees. gh is the only reliable merge signal: a squash
#    merge leaves the branch looking unmerged to git.
cleaned=""
kept=""
newer=""
failed=""
if ! command -v gh >/dev/null 2>&1 || ! gh auth status >/dev/null 2>&1; then
    printf 'sync-main: gh is missing or not logged in — cannot tell which PRs merged, so nothing was cleaned up.\n'
else
    pairs=$(git -C "$repo" worktree list --porcelain | awk '
        /^worktree / { path = substr($0, 10) }
        /^branch /   { b = substr($0, 8); sub("^refs/heads/", "", b); print path "\t" b }')
    while IFS="$tab" read -r path branch <&3; do
        case $path in "$repo/.worktrees/"*) ;; *) continue ;; esac
        [ "$(head -n 1 "$path/thoughts/TEAM_HOME" 2>/dev/null)" = "$state" ] || continue
        merged_head=$(cd -- "$repo" && gh pr list --head "$branch" --state merged --limit 1 \
            --json headRefOid --jq '.[0].headRefOid // empty' 2>/dev/null </dev/null)
        [ -n "$merged_head" ] || continue
        name=${path##*/}
        if [ "$(git -C "$path" rev-parse HEAD 2>/dev/null)" != "$merged_head" ]; then
            newer="$newer $name"
        elif [ -n "$(git -C "$path" status --porcelain 2>/dev/null)" ]; then
            kept="$kept $name"
        elif sh "$dir/worktree-cleanup.sh" "$name" "$branch" 1>&2 </dev/null; then
            cleaned="$cleaned $name"
        else
            failed="$failed $name"
        fi
    done 3<<EOF
$pairs
EOF
fi
[ -n "$cleaned" ] && printf 'cleaned up (PR merged):%s\n' "$cleaned"
[ -n "$newer" ] && printf 'kept, PR merged but the branch has commits it did not merge — ask the user:%s\n' "$newer"
[ -n "$kept" ] && printf 'kept, PR merged but uncommitted changes inside — ask the user:%s\n' "$kept"
[ -n "$failed" ] && printf 'cleanup failed (see above) — resolve with the user:%s\n' "$failed"

# 3. Tell every member holding a topic to rebase; rebase your own topic's worktrees here.
me=$(sh "$internal/whoami.sh" 2>/dev/null) || me=""
told=""
mine=""
for f in "$state"/topics/*/owner; do
    [ -f "$f" ] || continue
    owner=$(head -n 1 "$f")
    if [ "$owner" = "$me" ]; then
        mine=yes
        continue
    fi
    if topic_own_pane; then
        sh "$dir/../team/send-message.sh" "$owner" \
            "main is synced to origin/main${cleaned:+ (cleaned up:$cleaned)}. Run rebase-worktrees.sh to rebase your topic's worktrees onto main." \
            || { printf 'sync-main: could not message %s\n' "$owner"; continue; }
    fi
    told="$told $owner"
done
[ -n "$told" ] && printf 'told to rebase:%s\n' "$told"
if [ -n "$mine" ]; then
    printf 'rebasing your own topic'"'"'s worktrees:\n'
    sh "$dir/rebase-worktrees.sh"
fi
exit 0
