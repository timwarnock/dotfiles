#!/bin/sh
# label-pane.sh — set THIS pane's @persona label to "[ <Name> ]". The bootstrap
# (init-persona.sh) runs it instead of raw `tmux`, because whoami.sh, resolve-pane.sh and
# worker-states.sh read this label and it is therefore team state. Internal.
# Usage: label-pane.sh <Name>
set -u

[ -n "${TMUX:-}" ] || { printf 'label-pane.sh: not inside tmux\n' >&2; exit 1; }
[ "$#" -eq 1 ] || { printf 'usage: label-pane.sh <Name>\n' >&2; exit 1; }

tmux set-option -p -t "$TMUX_PANE" @persona "[ $1 ]"
