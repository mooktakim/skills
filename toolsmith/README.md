# toolsmith

Coding agents repeat the same shell patterns hundreds of times: a Python heredoc that opens a file, asserts some text is there, replaces it and writes it back; a `date`/`mkdir`/heredoc chain to add a history log entry; a loop of CI checks. This plugin finds those patterns in your Claude Code or Codex history and replaces them with small Rust commands that do one job each, have a guide written for an LLM, and are tested against that guide. It then measures whether the agent uses them and whether they help.

## Install

```
/plugin marketplace add mooktakim/skills
/plugin install toolsmith@mooktakim
```

Start a new session after installing or updating. In [Codex](../README.md#codex-and-opencode), trust the hooks to receive the installed command paths. Use the full path in place of the command name in examples.

To use the plain names in every shell and agent, link the commands from a checkout of this repository into a directory on your PATH:

```
ln -s "$PWD"/toolsmith/bin/toolsmith-* ~/.local/bin/
```

Run it from the repository root. The links run the checkout's current source, so they need no update step; run it again only for a new command. In Claude Code they win over the plugin's own copies when that directory comes first on PATH.

## Commands

| Command | Job |
|---------|-----|
| `toolsmith-text-replace` | Replace exact, literal text in existing files as one all-or-nothing change. |
| `toolsmith-history-add` | Add one new entry file to the project's `docs/log` history. |
| `toolsmith-file-lines` | Print numbered line ranges from several files in one call. |
| `toolsmith-check-run` | Run a check command, printing only its outcome with any failures. |
| `toolsmith-files-write` | Create several new files from one stdin bundle, never overwriting by accident. |
| `toolsmith-json-set` | Set one value in a JSON file, keeping its existing layout. |
| `toolsmith-ci-wait` | Wait for the CI runs of one commit to finish, printing only what failed. |
| `toolsmith-pr-land` | Merge a pull request, then return the local clone to its updated base branch. |
| `toolsmith-conflict-resolve` | Resolve git merge-conflict blocks in files as one all-or-nothing change. |

Run any command with `--help` for a summary, or `--llm` for the full guide: when to use it, input format, exit codes and tested examples.

## How it works

- **Build on first use.** Claude Code puts a plugin's `bin/` on the Bash tool's PATH. Each file there is a two-line shim that builds its Rust binary (`cargo build --release`) the first time it runs and again whenever the source is newer, then runs it. Codex uses a private temporary build directory for each installed version.
- **Nothing shadows a tool unnoticed.** Every name starts with `toolsmith-`. In Claude Code a session hook checks PATH, and a tool whose name another command already has is left out of Claude's list, with a warning.
- **Command discovery.** The `SessionStart` hook lists each command with its one-line job, and the `SubagentStart` hook gives every subagent the same list (a subagent never sees the session-start note). The `PreToolUse` hook watches Bash commands: when one matches the pattern a tool replaces (from `families.json`), it reminds the agent of the tool, once per session or subagent and tool. In a command that already runs a toolsmith command, it checks the rest: an edit followed by `bin/rails test | tail` in one call still gets the reminder, and the edit's own heredoc never matches. The hook never blocks unless you switch a tool to `"mode": "block"`, and if it cannot run, the command runs as normal. Only `toolsmith-text-replace` blocks now: a plain in-place `sed` that finds no match says nothing. It leaves alone the edits the tool does not fit (`lib/shell_edits.rb`): edits of temporary files, scripts that compute the text or check their own matches, and commands that are only quoted in a file being written.
- **One contract for every tool.** One job, a `toolsmith-<object>-<verb>` name, a complete `--llm` guide, and examples that the test suite runs against the real binary, checking every file before and after. See [references/contract.md](references/contract.md).

## Finding new tools and measuring them

For Codex, follow the [marketplace instructions](../README.md#codex-and-opencode). Run `ruby toolsmith/scripts/analyse scan --codex` from the checkout root to inspect local sessions. Use `--codex` for examples and adoption too. Use `--projects DIR` to override the session directory. Keep Codex snapshots in `toolsmith/metrics/codex-weekly.json`. Counts cover direct shell calls with recorded arguments. Failures require a recorded exit code in the immediate result.

The `toolsmith` skill has three workflows. Ask in plain words ("scan my Claude history for tool ideas", "build that tool", "are the toolsmith tools helping?") or run `/toolsmith:toolsmith`.

```mermaid
flowchart LR
  hist[("Claude Code<br/>history")] -->|"scan"| rank["Ranked repeated<br/>shell patterns"]
  rank -->|"you choose"| build["New toolsmith-* command<br/>with an --llm guide<br/>and tested examples"]
  build --> hook["Hook reminds Claude<br/>when it uses the old pattern"]
  hook --> log[("Usage log")]
  log -->|"adoption review"| rank
```

1. **Scan.** `scripts/analyse scan` reads `~/.claude/projects` (2.5 GB in about 8 seconds) and ranks the repeated patterns. `scripts/analyse examples` shows real commands for a pattern. Claude proposes a shortlist; you choose.
2. **Build.** Claude writes the tool's manifest first and shows you the design, then the code, the tests and a real trial run.
3. **Review adoption.** `scripts/analyse adoption` shows, per tool and week, tool calls against calls that still use the old pattern, plus failures, guide reads, and how often a reminder led to a run.

Two records feed the numbers:

- **The usage log** at `~/.local/state/toolsmith/usage.jsonl` (or `$XDG_STATE_HOME/toolsmith/`, or `$TOOLSMITH_LOG`): one line per run and per reminder, with the time, tool, exit code and duration. It never holds arguments or input. Set `TOOLSMITH_LOG=` (empty) to turn it off.
- **Weekly snapshots** in `metrics/weekly.json`: counts only, committed with each scan, with a second set for interactive sessions alone (headless Bridge and no-mistakes workers run with the hooks off). Claude Code deletes transcripts after `cleanupPeriodDays` (30 by default), and the snapshot keeps the trend after that.

In a checkout of this repository, the session-start note says when a scan is more than a week old. Other projects never see it: scans run here, when you choose.

## Requirements

- Rust (`cargo`) to build the tools on first use. Without it, a command explains how to install Rust.
- The GitHub CLI (`gh`), signed in, for `toolsmith-ci-wait` and `toolsmith-pr-land`.
- Ruby (the macOS system Ruby is enough) for the hooks and the analysis.
- Codex CLI or Claude Code CLI or desktop. claude.ai and Cowork do not install plugins that ship a `bin/` directory.

---

Part of [mooktakim/skills](../README.md), a plugin marketplace for Claude Code and Codex. MIT licensed.
