#!/usr/bin/env bash
# SessionStart hook: when one of the project's Rails apps (hooks/rails-apps.sh)
# uses ViewComponent, tell the main session when to load the rails-view-component
# skill. Silent everywhere else. It also searches for the apps again, for every hook.
set -uo pipefail
root=${CLAUDE_PROJECT_DIR:-$PWD}
. "$(dirname "$0")/rails-apps.sh"
found=0
while IFS= read -r app; do
  [ -n "$app" ] || continue
  grep -qs '^ *view_component (' "$app/Gemfile.lock" || grep -qsE "^[[:space:]]*gem[[:space:]]+[\"']view_component[\"']" "$app/Gemfile" || continue
  found=1
  break
done <<EOF
$(rails_apps "$root" fresh)
EOF
[ "$found" -eq 1 ] || exit 0

cat <<'JSON'
{
  "hookSpecificOutput": {
    "hookEventName": "SessionStart",
    "additionalContext": "This Rails app uses ViewComponent and the rails-view-component plugin is installed. Before you create or change a component, its preview, or its test, load the rails-view-component:rails-view-component skill and follow it. Load it too before rendering or broadcasting components through Turbo Streams or frames, wiring a Stimulus controller to a component, or building a form inside a component, and for component library audits and ViewComponent upgrades. Prefer it over other ViewComponent or Turbo skills. A subagent you give this work to must load it as well."
  }
}
JSON
