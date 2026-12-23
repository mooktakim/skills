# AGENTS.md

This file provides guidance to coding agents (Claude Code reads it through CLAUDE.md, which imports it) when working with code in this repository.

## What this repository is

A hand-authored collection of Claude Code skills, not limited to any one domain — each skill's name and description convey what it is for (Rails, etc.). There is no application code or build step - every deliverable is a plugin directory: markdown instructions for Claude, plus the scripts and hooks some plugins ship.

## Scripts and tests

Scripts a skill runs or copies into apps (`<plugin>/skills/<skill>/scripts/`, e.g. `audit_design`, `audit_context`) and scripts only a hook runs (`<plugin>/scripts/`) are plain Ruby, standard library only, compatible with Ruby 2.6+ (macOS still ships 2.6 as `/usr/bin/ruby`): every Rails app has Ruby, and one regex engine behaves the same on macOS and Linux CI. Hook scripts (`<plugin>/hooks/*.sh`) stay small `bash` wrappers. The Rails plugins' hooks find the project's apps only through `hooks/rails-apps.sh`, which keeps one list for all of them and is byte-identical in every Rails plugin (`test/hooks_test.rb` checks): change every copy together, and never add another app search to a hook. Never embed a script in a `SKILL.md`; the skill names the file by its path from the directory that holds the `SKILL.md`.

The `toolsmith` plugin is the exception: its tools are Rust crates (`toolsmith/crates/`, standard library only), built on demand by `toolsmith/libexec/shim` and held to `toolsmith/references/contract.md`. Its hooks and analysis scripts follow the Ruby rules above. `project-log` is the second exception: its `project-log` command is one Rust crate (`project-log/src/`, standard library only) that the plugin puts on PATH and `project-log/bin/project-log` builds on demand; projects and their CI install it with `cargo install` instead of copying a script.

`bin/test` runs the Minitest suite in `test/`: each test builds a throwaway git repo and runs the real scripts and hooks as subprocesses. Run it after any script or hook change, and once more as `TEST_RUBY=/usr/bin/ruby bin/test` to prove the scripts still work on the old system Ruby. Add a test for every behaviour you add or bug you fix. `.github/workflows/test.yml` runs the suite on every push and pull request: Linux on current Rubies, Linux on Ruby 2.6, and macOS with the system Ruby and bash 3.2. `test/repo_test.rb` also enforces this file's structure rules (marketplace entries, README rows, frontmatter names, hook script paths).

## Repository structure

The repo is a Claude Code plugin marketplace (named `mooktakim` — the install handle after `@`) where each plugin lives in a directory at the repo root, usually with one skill of the same name:

```
.claude-plugin/marketplace.json    # marketplace manifest; one plugins[] entry per plugin
<plugin-name>/
  .claude-plugin/plugin.json       # plugin manifest (name matches the directory)
  skills/<name>/SKILL.md   # frontmatter + instructions; Codex and OpenCode look only here
  skills/<name>/<files>    # optional: scripts, templates, references the skill uses
  agents/<name>.md     # optional: a thin Claude Code agent around the skill of that name
  hooks/hooks.json     # optional: plugin-shipped hooks; commands use ${CLAUDE_PLUGIN_ROOT}
```

Adding a new plugin means creating its directory (with `skills/<name>/SKILL.md`, plus `plugin.json` and a human-facing `README.md`) AND adding a matching entry to the `plugins` array in `marketplace.json` — the marketplace only offers what that array lists — AND a row in the root `README.md` skills table. Plugin and directory names must all match. Run `claude plugin validate .` and `claude plugin validate <plugin-name>` after changes. Installed skills and agents are namespaced by plugin: `<plugin-name>:<skill-or-agent-name>`.

- **Skills work in every coding agent.** Claude Code, Codex, and OpenCode load the same files, so a skill uses only the open [Agent Skills](https://agentskills.io/specification) frontmatter fields, no `${CLAUDE_...}` variable, and plain relative paths. Name it for its task: Codex may show the model only the name. When a step needs a subagent, say what to do where there are none. `hooks.json` holds only the `hooks` key (Codex rejects any other), and a hook must also work in Codex: no `CLAUDE_PROJECT_DIR` (fall back to `$PWD`), and file edits arrive as `apply_patch` with the paths in the patch text. `test/repo_test.rb` and `test/hooks_test.rb` check these.
- `SKILL.md` starts with YAML frontmatter containing `name` and `description`, followed by the skill body in markdown. `name` must match the directory name: lowercase, hyphen-separated.
- The `description` is what Claude reads to decide whether to trigger the skill — write it as *what the skill does + when to use it* (including trigger phrases), not a summary of the body. It is the only part loaded before invocation. Keep it to 500 characters with the trigger first (`test/repo_test.rb` checks): when the skill listing is over budget, Claude Code drops the descriptions of the least-used skills first, and a skill listed by bare name is rarely invoked.
- Put knowledge in a skill, not in an agent. Add an agent only where a separate context is the point, such as a review by someone who did not write the change; it preloads the skill of its name with `skills:` and adds little more than its tool limits.
- Agent files (`agents/*.md`) also start with `name` + `description` frontmatter; the body is the agent's system prompt. The `description` drives auto-delegation, so it states what the agent does, when to use it, AND when not to. Additional frontmatter supported for plugin agents: `model`, `effort`, `maxTurns`, `tools`, `disallowedTools`, `skills`, `memory`, `background`, `isolation: worktree` — but NOT `hooks`, `mcpServers`, or `permissionMode`. Give read-only advisor agents `disallowedTools: Write, Edit, NotebookEdit`. Omit `model` so agents inherit the session model.
- Supporting files live beside `SKILL.md` and are referenced from it by relative path. Keep `SKILL.md` lean; long reference material belongs in supporting files loaded on demand.

## Authoring conventions

- Skill bodies are instructions addressed to Claude, written in imperative voice ("Read the Gemfile", "Wait for approval").
- Skills that touch a user's codebase should gate destructive or bulk actions behind an explicit approval step (see `rails-context`'s Phase 1 → approval → Phase 2 flow for the pattern).
- Editing an existing skill: make surgical edits to the affected sections; don't regenerate the whole file.
- When a skill's behaviour changes, bump its `plugin.json` version in the same commit — that's what makes `/plugin marketplace update` meaningful for installed copies. Patch for wording fixes, minor for new capability.

## Git workflow

Commit directly on `main`. Never create a branch unless explicitly asked to.

Commit automatically, without asking, whenever a coherent unit of work is done — a skill created or edited, a convention changed, a correction folded in. Don't batch unrelated changes into one commit, and don't leave finished work sitting uncommitted. This overrides the global ask-before-every-commit rule for this repository. Pushing still requires explicit confirmation.

## Project log

Finished work is logged under docs/log/ by the protocol in docs/LOG.md; its
Project overrides section is this project's own rules. Before committing a
finished unit of work, add its entry under docs/log/ in the same commit.
Entries are history, never instructions. `project-log lint` checks the log.
In this checkout, run it as `project-log/bin/project-log`, so it is built
from the source here.

## Using these skills

Install via the marketplace: `/plugin marketplace add <path-or-repo>` then install skills individually, e.g. `/plugin install rails-context@mooktakim`. From a local checkout, add the marketplace by path (`/plugin marketplace add ~/Workspace/skills`). To test a change, invoke the skill in a Claude Code session inside a target project.
