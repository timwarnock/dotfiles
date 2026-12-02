#!/bin/sh
# list-topics.sh [archive] — list topics. Manager or worker.
#
#   list-topics.sh           the open topics: held ones, then waiting ones
#   list-topics.sh archive   the finished topics, newest first
#
# Output is tab-separated under a heading per group:
#   held:     <name>  <holder>  <assigned|one-off>  <summary>
#   waiting:  <name>  <summary>                     (doc written, nobody holds it)
#   archive:  <id>  <holder>  <assigned|one-off|dropped>  <summary>
#             (a dropped topic was archived while waiting: its holder is "nobody")
# The summary is the first line of the topic doc. Read one with show-topic.sh <name|id>.
set -u

[ "$#" -le 1 ] || { printf 'usage: list-topics.sh [archive]\n' >&2; exit 1; }

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prog=list-topics
. "$dir/../internal/topics.sh"

case ${1:-} in
    '')
        held=""
        waiting=""
        for doc in "$thoughts"/topic-*.md; do
            [ -f "$doc" ] || continue
            name=${doc##*/topic-}
            name=${name%.md}
            if owner=$(topic_owner "$name"); then
                origin=$(head -n 1 "$state/topics/$name/origin" 2>/dev/null)
                held="$held$(printf '%s\t%s\t%s\t%s' "$name" "$owner" "${origin:-assigned}" "$(topic_summary "$doc")")
"
            else
                waiting="$waiting$(printf '%s\t%s' "$name" "$(topic_summary "$doc")")
"
            fi
        done
        printf '## held (name, holder, how it started, summary)\n'
        if [ -n "$held" ]; then printf '%s' "$held"; else printf 'none\n'; fi
        printf '\n## waiting (name, summary)\n'
        if [ -n "$waiting" ]; then printf '%s' "$waiting"; else printf 'none\n'; fi
        ;;
    archive)
        printf '## archive, newest first (id, holder, how it started, summary)\n'
        found=0
        for d in $(ls -1 "$state/archive" 2>/dev/null | sort -r); do
            [ -d "$state/archive/$d" ] || continue
            found=1
            owner=$(head -n 1 "$state/archive/$d/owner" 2>/dev/null)
            origin=$(head -n 1 "$state/archive/$d/origin" 2>/dev/null)
            [ -n "$owner" ] || { owner=nobody; origin=dropped; }
            printf '%s\t%s\t%s\t%s\n' "$d" "$owner" "${origin:-assigned}" "$(topic_summary "$state/archive/$d/topic.md")"
        done
        [ "$found" = 1 ] || printf 'none\n'
        ;;
    *)
        printf 'usage: list-topics.sh [archive]\n' >&2
        exit 1
        ;;
esac
