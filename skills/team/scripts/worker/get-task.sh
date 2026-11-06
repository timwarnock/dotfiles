#!/bin/sh
# get-task.sh — print THIS worker's current task, or "idle". Worker script.
# The worker is FILE-BLIND (D21): this prints ONLY the task prose; it never reveals the
# check or any protocol path. Read-only w.r.t. the slot and idempotent (E1): safe to
# re-run on a reset; the slot is the single source of truth.
#
# Two kinds of task, told apart by the slot's `origin` file:
#   absent          -> the manager delegated it. A task with no check gets the
#                      non-production guardrail (D13) appended.
#   holds `user`    -> the user started it directly in this pane (start-task.sh). No check
#                      exists and none is expected, so no guardrail: the user asked for
#                      this work and is the one judging it.
#
# On an active task it also sets the pane's status-line options: @task marks the pane as
# running (`1` = delegated -> green/blue badge, `user` = the user's one-off -> red badge)
# and @branch carries the badge text — the task's worktree branch when one was recorded,
# else the short label a one-off was started with. Both are cleared by finish-task /
# cancel-task, not here.
set -u

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
state=$(sh "$dir/../internal/state-dir.sh") || exit 1
name=$(sh "$dir/../internal/whoami.sh") || exit 1
slot="$state/slots/$name"

if [ ! -f "$slot/task" ]; then
    printf 'idle — no task. Await instructions from the user.\n'
    exit 0
fi

# Who started this task: the user (origin file holds `user`) or the manager (no origin).
started_by=manager
[ -s "$slot/origin" ] && started_by=$(head -n 1 "$slot/origin")

cat "$slot/task"

# The pane options below touch the REAL pane: the TEAM_STATE / TEAM_NAME overrides redirect
# which state and which name this script acts on, but they do NOT redirect $TMUX_PANE. With
# either override in play the caller is deliberately running outside this pane's real
# identity (exercising the scripts), so leave the pane's status line alone.
own_pane=yes
[ -n "${TEAM_STATE:-}" ] && own_pane=no
[ -n "${TEAM_NAME:-}" ] && own_pane=no

# Status-line options. Idempotent; both are cleared by finish-task / cancel-task, not here.
if [ -n "${TMUX:-}" ] && [ "$own_pane" = yes ]; then
    if [ "$started_by" = user ]; then
        tmux set-option -p -t "$TMUX_PANE" @task user 2>/dev/null || true
    else
        tmux set-option -p -t "$TMUX_PANE" @task 1 2>/dev/null || true
    fi
    badge=""
    [ -s "$slot/branch" ] && badge=$(head -n 1 "$slot/branch")
    [ -z "$badge" ] && [ -s "$slot/label" ] && badge=$(head -n 1 "$slot/label")
    [ -n "$badge" ] && tmux set-option -p -t "$TMUX_PANE" @branch "$badge" 2>/dev/null || true
fi

if [ "$started_by" = user ]; then
    cat <<'EOF'

--- TASK YOU STARTED FOR THE USER (not delegated by the manager) ---
There is no acceptance check for this task; finish-task.sh will record DONE. The user is
in this pane and is your source of truth: your goal is to work out exactly what the user
wants and deliver that, asking the user one question at a time whenever anything is unclear.
You end the task with finish-task.sh as normal — but first ask the user to confirm the work
is what they wanted and is done, and wait for that confirmation before running it.
EOF
elif [ ! -f "$slot/check.sh" ]; then
    cat <<'EOF'

--- CHECKLESS (non-production) TASK ---
Keep your edits within non-production code. If completing this requires editing
production code, stop and report that with finish-task.sh — it should have gone
through the gated (checked) path instead.
EOF
fi
