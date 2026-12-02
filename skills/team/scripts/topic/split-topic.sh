#!/bin/sh
# split-topic.sh <name> — ask the manager to take a second topic out of THIS worker's
# conversation. Worker. Run it only after the user agreed to split, and after writing the
# new topic up in thoughts/topic-<name>.md.
#
# Sends the manager (pane 0) one line naming the topic, its summary and its doc. The topic
# waits, held by nobody, until the manager has confirmed with the user that it really is a
# separate topic and then takes it (start-topic.sh) or assigns it (assign-topic.sh). The
# worker carries on with its own topic.
set -u

[ "$#" -eq 1 ] || { printf 'usage: split-topic.sh <name>\n' >&2; exit 1; }

name=$1
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prog=split-topic
. "$dir/../internal/topics.sh"

topic_valid_name "$name" || exit 1
doc=$(topic_doc "$name")
[ -f "$doc" ] || { printf 'split-topic: no topic doc at %s — write it there first.\n' "$doc" >&2; exit 1; }
if owner=$(topic_owner "$name"); then
    printf 'split-topic: topic "%s" is already held by %s.\n' "$name" "$owner" >&2
    exit 1
fi

sh "$dir/../team/send-message.sh" manager \
    "SPLIT REQUEST — topic $name: $(topic_summary "$doc"). The user agreed to split it off. Doc: $doc" || exit 1

printf 'sent the split request for topic "%s" to the manager. Carry on with your own topic.\n' "$name"
