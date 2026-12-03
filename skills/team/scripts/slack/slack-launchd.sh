#!/bin/sh
# slack-launchd.sh install|remove|status — keep the Slack sync's watcher running, also while
# every session on Slack sits idle. The user runs it, once. macOS only: launchd is not
# portable (elsewhere a crontab line that runs `slacksync.py ensure` does the same).
#
# install  writes the launchd agent ~/Library/LaunchAgents/<label>.plist and loads it. From
#          then on, and after every login, launchd runs slack-keepalive.sh (beside this
#          script) with /bin/sh every 30 seconds: it starts the watcher when a pane is on
#          Slack and no watcher runs. It respects `slacksync.py stop`, and it does nothing
#          while no pane is on Slack.
# remove   unloads the agent and deletes the file.
# status   says whether the agent is loaded, and what launchd knows of it.
#
# A watcher that the agent starts has launchd's environment, not a shell's: it has no
# $SLACK_BOT_TOKEN, so it cannot serve a pane on the bot route.
#
# To try it out apart from the real one: SLACKSYNC_LAUNCHD_LABEL names another agent, and
# SLACKSYNC_STATE and SLACKSYNC_TMUX_SOCKET, when set, are handed on to it.
set -u

[ "$#" -eq 1 ] || { printf 'usage: slack-launchd.sh install|remove|status\n' >&2; exit 1; }
[ "$(uname -s)" = Darwin ] || { printf 'slack-launchd: launchd is macOS only\n' >&2; exit 1; }

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
label=${SLACKSYNC_LAUNCHD_LABEL:-local.team.slack-sync}
plist="$HOME/Library/LaunchAgents/$label.plist"
domain="gui/$(id -u)"

loaded() { launchctl print "$domain/$label" >/dev/null 2>&1; }

unload() {
    loaded || return 0
    launchctl bootout "$domain/$label" 2>/dev/null
    n=0
    while loaded && [ "$n" -lt 10 ]; do sleep 1; n=$((n + 1)); done
    ! loaded
}

# One <key>NAME</key><string>VALUE</string> pair for the agent's environment, when VALUE is set.
env_pair() {
    [ -n "$2" ] && printf '        <key>%s</key><string>%s</string>\n' "$1" "$2"
    return 0
}

case $1 in
install)
    python=$(command -v python3) || { printf 'slack-launchd: python3 was not found\n' >&2; exit 1; }
    tmux=$(command -v tmux) || { printf 'slack-launchd: tmux was not found\n' >&2; exit 1; }
    bins=$(dirname -- "$python")   # where the agent finds python3 and tmux
    [ "$(dirname -- "$tmux")" = "$bins" ] || bins="$bins:$(dirname -- "$tmux")"
    state=${SLACKSYNC_STATE:-}
    socket=${SLACKSYNC_TMUX_SOCKET:-}
    # The values go into XML as they are.
    case "$label$bins$dir$state$socket" in
        *[\&\<\>]*) printf 'slack-launchd: a path or the label holds one of & < >: refused\n' >&2; exit 1 ;;
    esac
    [ -f "$dir/slack-keepalive.sh" ] || { printf 'slack-launchd: %s/slack-keepalive.sh is missing\n' "$dir" >&2; exit 1; }
    unload || { printf 'slack-launchd: the agent that is loaded could not be unloaded\n' >&2; exit 1; }
    mkdir -p "$HOME/Library/LaunchAgents" || exit 1
    {
        printf '<?xml version="1.0" encoding="UTF-8"?>\n'
        printf '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">\n'
        printf '<plist version="1.0">\n<dict>\n'
        printf '    <key>Label</key><string>%s</string>\n' "$label"
        printf '    <key>ProgramArguments</key>\n    <array>\n'
        printf '        <string>/bin/sh</string>\n        <string>%s</string>\n' "$dir/slack-keepalive.sh"
        printf '    </array>\n'
        printf '    <key>StartInterval</key><integer>30</integer>\n'
        printf '    <key>RunAtLoad</key><true/>\n'
        # The watcher that a run starts must outlive that run.
        printf '    <key>AbandonProcessGroup</key><true/>\n'
        # The watcher drives a browser: only in the user's graphical session.
        printf '    <key>LimitLoadToSessionType</key><string>Aqua</string>\n'
        printf '    <key>EnvironmentVariables</key>\n    <dict>\n'
        env_pair PATH "$bins:/usr/bin:/bin:/usr/sbin:/sbin"
        env_pair SLACKSYNC_STATE "$state"
        env_pair SLACKSYNC_TMUX_SOCKET "$socket"
        printf '    </dict>\n</dict>\n</plist>\n'
    } > "$plist" || exit 1
    launchctl bootstrap "$domain" "$plist" || { printf 'slack-launchd: launchd did not load %s\n' "$plist" >&2; exit 1; }
    printf 'installed: launchd agent %s (%s). Every 30 seconds it starts the watcher when a pane is on Slack and no watcher runs.\n' "$label" "$plist"
    ;;
remove)
    unload || { printf 'slack-launchd: the agent could not be unloaded\n' >&2; exit 1; }
    rm -f "$plist"
    printf 'removed: launchd agent %s\n' "$label"
    ;;
status)
    if loaded; then
        printf 'loaded: launchd agent %s\n' "$label"
        launchctl print "$domain/$label" | grep -E '^[[:space:]]*(state|runs|last exit code|run interval) = '
    else
        printf 'not loaded: launchd agent %s\n' "$label"
    fi
    [ -f "$plist" ] && printf 'file: %s\n' "$plist"
    exit 0
    ;;
*)
    printf 'usage: slack-launchd.sh install|remove|status\n' >&2
    exit 1
    ;;
esac
