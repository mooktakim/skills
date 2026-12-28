#!/usr/bin/env bash
# Claude Code already exposes the command on PATH.
[ -n "${PLUGIN_ROOT:-}" ] && [ -x "$PLUGIN_ROOT/bin/project-log" ] || exit 0
printf 'For projects using docs/LOG.md, run `%q lint` from the project directory.\n' "$PLUGIN_ROOT/bin/project-log"
