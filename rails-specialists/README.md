# rails-specialists

Two read-only reviewers for Rails apps. A reviewer that did not write a change finds more in it than the session that did, and its file reading stays out of the main conversation.

Both are stack-agnostic: they read the Gemfile and the neighbouring code first, and review against the project's own conventions.

## Install

```
/plugin marketplace add mooktakim/skills
/plugin install rails-specialists@mooktakim
```

For Codex and OpenCode, see the [root README](../README.md#codex-and-opencode).

## What it ships

| Reviewer | What it checks |
|---|---|
| `rails-reviewer` | A diff or branch: correctness bugs, Rails conventions, migration safety, layering, test coverage |
| `rails-security` | Brakeman and dependency advisories, then authorization, injection, mass assignment, uploads, and secrets by hand |

Each one is a skill that holds the instructions, plus a small Claude Code agent of the same name that loads the skill and has the file editing tools turned off. In other coding agents, the skill asks for a subagent that follows it, or does the review in place when there are none.

A `SessionStart` hook, in Rails projects only, says when to start them without being asked: `rails-reviewer` after a change and before a commit or PR (trivial changes skipped), and `rails-security` when a change touches auth, money, uploads, or secrets, and before a production deploy. When several reviews apply to one change (including `rails-design-system:design-reviewer`), it asks for them in one message, so they run in parallel. A review costs roughly 100-200k tokens for a feature-sized diff; that is the deliberate trade for catching bugs before they merge.

```mermaid
flowchart LR
  main["Main session"]
  main -->|"after a change,<br/>before commit or PR"| rr["rails-reviewer"]
  main -->|"auth, money,<br/>uploads, secrets"| rs["rails-security"]
  rr & rs --> report["Findings with evidence,<br/>back to the main session"]
```

They report findings and never fix them: the main session does that, or tells you what it deferred.

## Usage

Mostly you just work, and the reviews run before a commit. To start one yourself, ask for it, or @-mention it:

```
@rails-specialists:rails-security audit the changes on this branch
```

## Upgrading from 0.6

Version 0.7.0 removed `rails-model`, `rails-jobs`, `rails-deploy`, `rails-upgrade`, `rails-debugger`, and `rails-performance`: they were almost never used.

## Requirements

- A Rails application.
- Optional: Brakeman and bundler-audit, which `rails-security` runs when the app has them.

---

Part of [mooktakim/skills](../README.md), a plugin marketplace for Claude Code. MIT licensed.
