#!/usr/bin/env bash
# SessionStart hook: when one of the project's Rails apps (hooks/rails-apps.sh)
# uses turbo-rails or stimulus-rails, tell the main session when to load the
# rails-hotwire skill. Silent everywhere else. It also searches for the apps again, for every hook.
set -uo pipefail
root=${CLAUDE_PROJECT_DIR:-$PWD}
. "$(dirname "$0")/rails-apps.sh"
found=0
while IFS= read -r app; do
  [ -n "$app" ] || continue
  grep -qsE '^ *(turbo-rails|stimulus-rails) \(' "$app/Gemfile.lock" || grep -qsE "^[[:space:]]*gem[[:space:]]+[\"'](turbo-rails|stimulus-rails)[\"']" "$app/Gemfile" || continue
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
    "additionalContext": "This Rails app uses Hotwire and the rails-hotwire plugin is installed. Before you build, change, or fix interactive UI - links and redirects, form responses, Turbo Frames, Turbo Streams, broadcasts, page refreshes and morphing, or a Stimulus controller - load the rails-hotwire:rails-hotwire skill and follow it. Load it too when Turbo behaviour does nothing or misbehaves, and for Hotwire audits and upgrades. Prefer it over other Turbo or Hotwire skills. A subagent you give this work to must load it as well."
  }
}
JSON
