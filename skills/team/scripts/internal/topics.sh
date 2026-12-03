#!/bin/sh
# topics.sh — shared state and helpers for the topic scripts. SOURCE this (do not run it),
# after setting `dir` to the caller's own directory and `prog` to the caller's name:
#     dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
#     prog=assign-topic
#     . "$dir/../internal/topics.sh"
#
# It resolves the team state through state-dir.sh (exiting when this is not the ticket
# worktree or one of its PR worktrees) and sets:
#   internal  this directory (the internal scripts)
#   state     <home>/thoughts/.team
#   thoughts  <home>/thoughts — where every topic doc lives, as topic-<name>.md
#
# State layout under $state:
#   topics/<name>/owner       the member holding the topic (absent = nobody holds it)
#   topics/<name>/origin      `assigned` (by the manager, or the manager taking it itself) or
#                             `one-off` (the user started it directly with a worker)
#   topics/<name>/worktrees   one worktree name per line, recorded by worktree-create.sh
#   archive/<when>-<name>/    a finished topic: topic.md, owner, origin, worktrees, result
#                             (a topic dropped while waiting has no owner)
#
# A topic doc with no owner is waiting: written up (by the manager, or by a worker asking for
# a split) and not yet held by anyone. Internal; never called directly by an LLM.

internal=$(CDPATH= cd -- "$dir/../internal" && pwd)
state=$(sh "$internal/state-dir.sh") || exit 1
thoughts=$(dirname -- "$state")

# topic_doc <name> — the path of a topic's doc.
topic_doc() {
    printf '%s/topic-%s.md\n' "$thoughts" "$1"
}

# topic_summary <file> — the one-line summary: the first line of a topic doc.
topic_summary() {
    head -n 1 "$1" 2>/dev/null
}

# topic_owner <name> — print who holds <name>; fails when nobody does.
topic_owner() {
    [ -s "$state/topics/$1/owner" ] && head -n 1 "$state/topics/$1/owner"
}

# topic_held_by <member> — print the name of the topic <member> holds; fails when none.
topic_held_by() {
    for _t_f in "$state"/topics/*/owner; do
        [ -f "$_t_f" ] || continue
        [ "$(head -n 1 "$_t_f")" = "$1" ] || continue
        _t_n=${_t_f%/owner}
        printf '%s\n' "${_t_n##*/}"
        return 0
    done
    return 1
}

# topic_origin_text <origin> — how an origin reads to the user.
topic_origin_text() {
    case $1 in
        one-off) printf 'one-off, started in that pane\n' ;;
        *) printf 'assigned by the manager\n' ;;
    esac
}

# topic_is_manager — succeed when THIS pane is pane 0, the manager. $TEAM_PANE overrides the
# pane index for testing, as in init-persona.sh.
topic_is_manager() {
    if [ -n "${TEAM_PANE:-}" ]; then
        [ "$TEAM_PANE" = 0 ]
    else
        [ -n "${TMUX:-}" ] && [ "$(tmux display-message -t "$TMUX_PANE" -p '#{pane_index}')" = 0 ]
    fi
}

# topic_valid_name <name> — refuse a name that cannot be both a file name and a status-line
# badge: letters, digits, ".", "_" and "-", not starting with "-" or ".", at most 24 long.
topic_valid_name() {
    case $1 in
        '' | -* | .* | *[!A-Za-z0-9._-]*)
            printf '%s: "%s" is not a valid topic name. Use letters, digits, ".", "_" and "-", not starting with "-" or ".".\n' "$prog" "$1" >&2
            return 1 ;;
    esac
    [ "${#1}" -le 24 ] || {
        printf '%s: topic name "%s" is %s characters; keep it to 24 or fewer.\n' "$prog" "$1" "${#1}" >&2
        return 1
    }
}

# topic_own_pane — succeed when this script may touch THIS pane and message other panes.
# The TEAM_STATE / TEAM_NAME overrides redirect which state and which name a script acts on,
# but not $TMUX_PANE: with either set, the caller is deliberately running outside this pane's
# real identity (exercising the scripts), so the real panes are left alone.
topic_own_pane() {
    [ -n "${TMUX:-}" ] && [ -z "${TEAM_STATE:-}" ] && [ -z "${TEAM_NAME:-}" ]
}

# topic_badge <pane> <name> <origin> — show a held topic on a pane's status line: @topic is
# the badge text, @topic_origin picks its color (~/.claude/status.sh).
topic_badge() {
    tmux set-option -p -t "$1" @topic "$2" 2>/dev/null || true
    tmux set-option -p -t "$1" @topic_origin "$3" 2>/dev/null || true
}

# topic_unbadge <pane> — clear a pane's topic badge (an idle member shows its plain branch).
topic_unbadge() {
    tmux set-option -pu -t "$1" @topic 2>/dev/null || true
    tmux set-option -pu -t "$1" @topic_origin 2>/dev/null || true
}
