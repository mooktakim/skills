#!/usr/bin/env bash
# SessionStart hook: in a project whose CI could run fewer tests, ask the session to suggest lean-ci once. Silent when the project has the
# list, has no CI, has few tests, has a build tool that chooses by itself, or said no (a "lean-ci: no" line in AGENTS.md or CLAUDE.md).
set -uo pipefail
# After a compaction or a resume the session has heard it already.
case "$(cat)" in *'"source":"compact"'* | *'"source": "compact"'* | *'"source":"resume"'* | *'"source": "resume"'*) exit 0 ;; esac
root=$(git -C "${CLAUDE_PROJECT_DIR:-$PWD}" rev-parse --show-toplevel 2>/dev/null) || exit 0
cd "$root" || exit 0

[ -e .github/test-areas.yml ] && exit 0
for file in nx.json turbo.json pants.toml WORKSPACE WORKSPACE.bazel MODULE.bazel; do [ -e "$file" ] && exit 0; done
grep -qs 'lean-ci: no' AGENTS.md CLAUDE.md && exit 0
ci=$(git ls-files -- '.github/workflows/*.yml' '.github/workflows/*.yaml' .gitlab-ci.yml .circleci/config.yml .buildkite Jenkinsfile) || exit 0
[ -n "$ci" ] || exit 0

# Under this many test files the whole suite is usually quick enough.
tests=$(git ls-files | grep -cE '(_test|_spec|\.test|\.spec|Tests?)\.[A-Za-z]+$|(^|/)test_[^/]+\.py$')
[ "$tests" -ge 50 ] || exit 0

cat <<JSON
{
  "hookSpecificOutput": {
    "hookEventName": "SessionStart",
    "additionalContext": "This project has CI and $tests test files, and no list that says which files run which tests (.github/test-areas.yml). Suggest the lean-ci:lean-ci skill to the user once in this session, in 1 or 2 sentences, when you report finished work or when CI comes up: it can make CI faster, because a change then runs only the tests that it can break. Read the skill's section 'Suggest it' first. Never set it up without the user's yes, and never let it delay what they asked for."
  }
}
JSON
