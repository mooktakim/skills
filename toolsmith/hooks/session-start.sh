#!/usr/bin/env bash
# SessionStart hook: list the toolsmith commands for Claude and, in a checkout of
# the toolsmith source, say when a history scan is due.
# Prefers the system Ruby, which starts fastest. Never fails the hook.
# Silent in Codex (it sets PLUGIN_ROOT) unless the user put the commands on PATH.
[ -n "${PLUGIN_ROOT:-}" ] && ! command -v toolsmith-check-run >/dev/null 2>&1 && exit 0
ruby=/usr/bin/ruby
[ -x "$ruby" ] || ruby=$(command -v ruby) || exit 0
"$ruby" --disable-gems "$(dirname "${BASH_SOURCE[0]}")/../scripts/registry" context 2>/dev/null
exit 0
