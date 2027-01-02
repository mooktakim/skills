#!/usr/bin/env bash
# Claude Code already exposes the command on PATH.
[ -n "${PLUGIN_ROOT:-}" ] && [ -x "$PLUGIN_ROOT/bin/project-log" ] || exit 0
command=$PLUGIN_ROOT/bin/project-log
# Use the plain name when the user linked this command into a directory on PATH.
# Another project-log there, such as an older cargo install, does not count.
found=$(type -P project-log) && grep -q PROJECT_LOG_TARGET_DIR "$found" 2>/dev/null && command=project-log
printf 'For projects using docs/LOG.md, run `%q lint` from the project directory.\n' "$command"
