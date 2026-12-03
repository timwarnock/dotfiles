#!/bin/sh
# slack-keepalive.sh — what the launchd agent of slack-launchd.sh runs every 30 seconds:
# start the Slack sync's watcher when a pane is on Slack and no watcher runs. It respects
# `slacksync.py stop`. launchd runs this script with /bin/sh; python3 and tmux are found
# through the PATH the agent sets. Internal.
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd) || exit 0
exec python3 "$dir/slacksync.py" ensure
