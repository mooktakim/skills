# lean-ci

Makes CI run only the tests that a change needs, and makes it plain why. Projects with many tests usually end at one of two bad places: every change runs everything, or clever rules choose the tests and nobody trusts them. This plugin puts one explicit list in the project, and stops when a file is not in it, so an agent that adds a file has to say what the file can break.

## Install

```
/plugin marketplace add mooktakim/skills
/plugin install lean-ci@mooktakim
```

## What it ships

- **The `lean-ci` skill** - surveys the project, shows the whole list and its risks, waits for approval, builds it, and proves that it can fail. In a project that has a list, it looks for gaps and for lines that run too much.
- **`bin/test_areas`**, a script that the skill copies into the project. It reads `.github/test-areas.yml`, and CI and people get the same answer from it.
- **A `SessionStart` hook** - in a project with CI, 50 test files or more and no list, it asks the agent to suggest the skill once. It is silent after that, and in every other project. `<!-- lean-ci: no -->` in the root `AGENTS.md` or `CLAUDE.md` turns it off for the project.
- **Templates** - the list, with its rules at the top, and a GitHub Actions workflow with one required check.

```mermaid
flowchart LR
  change["Changed files"] --> listed{"Each one in<br/>the list?"}
  listed -->|"no"| stop["Stops, and says<br/>how to add it"]
  listed -->|"yes"| run["Runs the tests of<br/>the areas that list them"]
  run --> gate["CI gate"]
  gate --> main["After the merge:<br/>every test"]
```

## Usage

The agent suggests it where it can help. Or ask for it in the project: "make CI run only what changed", or `/lean-ci:lean-ci`. Afterwards:

```sh
bin/test_areas               # what this branch runs, with what is not committed yet
bin/test_areas src/a.ts      # what a change to this file would run
bin/test_areas --run         # run it
bin/test_areas --check       # every file is listed, no line is dead, each test runs in one area
```

## Limits

- A pull request does not see every fault: the full run on the main branch after each merge finds the rest, so keep it.
- The list says what people wrote in it. The skill looks for missing lines, but no tool proves that there are none.
- A project whose build tool knows its own dependencies (Bazel, Nx, Turborepo, Pants) should use that instead.

## Requirements

- Git, and Ruby 2.6 or later, on the computers that run the script. No gems. The project itself can be in any language.
- The workflow template is for GitHub Actions; its gate uses `jq`. The script works with any CI.

---

Part of [mooktakim/skills](../README.md), a plugin marketplace for Claude Code. MIT licensed.
