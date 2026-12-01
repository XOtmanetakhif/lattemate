#!/bin/bash
# Run by Claude Code hooks that LatteMate adds to ~/.claude/settings.json. It records which
# Claude Code sessions are working, so LatteMate can turn itself off once all have finished.
#   busy  a prompt was sent        idle  Claude finished replying        end  the session closed
# Claude Code passes the session as JSON on stdin. This script must print nothing.
exec >/dev/null 2>&1
dir="$HOME/Library/Application Support/LatteMate/claude"
session=$(plutil -extract session_id raw -o - - | tr -cd 'A-Za-z0-9-')
[ -n "$session" ] || session=unknown
mkdir -p "$dir/busy"
case "${1:-}" in
    busy) touch "$dir/busy/$session" ;;
    idle) rm -f "$dir/busy/$session"; touch "$dir/last-stop" ;;
    end)  rm -f "$dir/busy/$session" ;;
esac
exit 0
