# Agent Skills

[![Test](https://github.com/mooktakim/skills/actions/workflows/test.yml/badge.svg)](https://github.com/mooktakim/skills/actions/workflows/test.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

A hand-authored collection of skills, agents, and hooks for coding agents, packaged in one marketplace for Claude Code and Codex. Install only the plugins you want.

The plugins share one aim: make the agent follow a project's real conventions, every session, without being told twice. They write those conventions into checked-in files, load them at the moment they matter, and back the most important rules with checks that run in hooks and CI.

The conventions go to `AGENTS.md`, so any coding agent can read them. Both clients load the same skill files.

## Install

### Claude Code

Add the marketplace once:

```
/plugin marketplace add mooktakim/skills
```

Then install the plugins you want:

```
/plugin install rails-context@mooktakim
```

Run `/plugin` to browse and manage everything interactively, and `/plugin marketplace update mooktakim` to pick up new versions. Start a new session after installing, so the plugin's hooks and commands load.

### Codex and OpenCode

The skills use the open [Agent Skills](https://agentskills.io) format, so other coding agents can load them too.

**Codex** reads the shared marketplace. Install plugins individually.

```
codex plugin marketplace add mooktakim/skills
codex plugin add rails-context@mooktakim
```

For local changes, use `codex plugin marketplace add "$PWD"` from the repository root in place of the first command. Run `codex plugin list` to check installation. Start a new session and select a skill with `$`, for example `$rails-context:rails-context`. Reviewers can run inline when delegation is unavailable.

Review and trust the hooks in Codex. The Toolsmith and Project Log hooks supply absolute paths to the installed commands. No checkout or shell configuration is required. To use the plain names instead, link the commands into a directory on your PATH: [Toolsmith](toolsmith/README.md#install), [Project Log](project-log/README.md). The first run needs Rust and Cargo. Codex builds the binaries in a private temporary directory and reuses them until the plugin changes or the directory is cleared.

The Rails hooks handle Codex shell commands and `apply_patch`. The context report cannot see every automatic instruction load in Codex. Toolsmith can scan local Codex sessions with `--codex`.

**OpenCode** loads the skills, but not the hooks or commands. Clone this repository and name it in `~/.config/opencode/opencode.json`:

```json
{ "skills": ["~/path/to/skills"] }
```

What works where:

| | Claude Code | Codex | OpenCode |
|---|---|---|---|
| Skills | yes | yes | yes |
| Hooks | yes | yes, after you trust them | no |
| Reviewers | as agents with the edit tools off | as subagents that follow the skill | as subagents that follow the skill |
| Command discovery | names on PATH | installed paths from hooks | add commands to PATH manually |

## Plugins

### Rails

| Plugin | What it does |
|--------|--------------|
| [`rails-context`](rails-context/) | Per-directory `AGENTS.md` context files across a Rails app, so the agent inherits each directory's conventions, with a drift audit and hooks that keep them current. |
| [`rails-design-system`](rails-design-system/) | Codifies the app's UI into a design system on Tailwind CSS v4 (role tokens, component specs, page patterns), enforced at edit time and in CI, with a design-reviewer agent. |
| [`rails-hotwire`](rails-hotwire/) | One standard for Turbo Drive, Frames, Streams, broadcasts, morphing, and Stimulus, with an app audit. |
| [`rails-view-component`](rails-view-component/) | One standard for ViewComponent libraries: writing, composing, testing, and wiring components into Turbo and Stimulus, with a library audit. |
| [`rails-minitest`](rails-minitest/) | One standard for Minitest suites: every kind of test, fixtures, helpers, speed, coverage, and flaky tests, with a suite audit. |
| [`rails-generators`](rails-generators/) | Makes the agent use Rails generators and commands instead of hand-writing their files, with a guard against hand-written migrations and edits to generated files. |
| [`rails-specialists`](rails-specialists/) | Two read-only reviewers, for code and for security, that check a change before you commit it. |

### Any project

| Plugin | What it does |
|--------|--------------|
| [`project-log`](project-log/) | An append-only work log in git: one immutable entry per finished unit of work, committed with the work, checked by a fast Rust command. |
| [`toolsmith`](toolsmith/) | Finds shell patterns in your Codex or Claude Code history and replaces them with small, tested, single-purpose Rust commands. |
| [`lean-ci`](lean-ci/) | Makes CI run only the tests that a change needs, from one explicit list, and stops when a changed file is not in the list. |

Each plugin's README covers what it ships, how to use it, and what it needs.

## How the Rails plugins fit together

```mermaid
flowchart LR
  subgraph know["Know the project"]
    ctx["rails-context<br/>code conventions<br/>per directory"]
    ds["rails-design-system<br/>how the UI looks"]
  end
  subgraph build["Build to the standard"]
    gen["rails-generators"]
    hw["rails-hotwire"]
    vc["rails-view-component"]
    mt["rails-minitest"]
  end
  subgraph review["Review before commit"]
    rr["rails-reviewer"]
    dr["design-reviewer"]
  end
  know --> build --> review
```

The Rails plugins work alone, and each one knows about the others:

- **`rails-context`** documents how the code is written, directory by directory. **`rails-design-system`** documents how the UI looks.
- **`rails-hotwire`**, **`rails-view-component`**, and **`rails-minitest`** set the standard for how interactive UI, components, and tests are built. None of them sets visual rules: those come from the design system.
- **`rails-generators`** keeps the agent on the framework's own commands for every file Rails can generate.
- **`rails-specialists`** reviews the result. Its `rails-reviewer` runs in parallel with the design system's `design-reviewer` when both apply.

## Requirements

- [Claude Code](https://code.claude.com), or [Codex or OpenCode](#codex-and-opencode).
- Ruby for the hooks and audit scripts. Any Ruby from 2.6 works, including the macOS system Ruby.
- [Rust](https://rustup.rs) (`cargo`) for `toolsmith` and `project-log`, which build their commands on first use.

## Development

Every plugin is a directory at the repository root with a `.claude-plugin/plugin.json` manifest and its skills in `skills/<name>/SKILL.md`. [`AGENTS.md`](AGENTS.md) holds the full authoring conventions, and [`docs/`](docs/) holds this repository's own notes (design decisions and a log of past work), not user documentation.

```sh
bin/test                          # Minitest suite: runs the real scripts and hooks in throwaway git repos
TEST_RUBY=/usr/bin/ruby bin/test  # the same suite on the macOS system Ruby
claude plugin validate .          # validate the marketplace manifest
```

CI runs the suite on Linux with current Rubies and Ruby 2.6, and on macOS with the system Ruby and bash 3.2.

## Author

Built and maintained by [Mooktakim Ahmed](https://mooktakim.com). Every plugin here started as a fix for a problem met while building real Rails apps with coding agents, and each one is still used daily on those projects. Read more about my work at [mooktakim.com](https://mooktakim.com).

Issues and pull requests are welcome.

## License

[MIT](LICENSE)
