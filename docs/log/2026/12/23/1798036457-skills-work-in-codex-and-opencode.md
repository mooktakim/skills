# Skills work in Codex and OpenCode, 12 agents become 3

The user asked for the plugins to work in Codex and other coding agents, and
agreed to keep only the three reviewers as agents.

- Every skill moved to `<plugin>/skills/<name>/`, with the references, scripts
  and templates it uses. Codex installed the old layout but loaded no skill.
- Skill text uses only the open Agent Skills format: `${CLAUDE_SKILL_DIR}` is
  gone, paths are relative to the `SKILL.md`.
- `hooks.json` files lost their `description` key, which Codex 0.142 rejects.
  The hooks fall back to `$PWD` for the project, and the migration guard, the
  design check and the context hand-over read the files of an `apply_patch`
  call. The toolsmith hooks stay silent in Codex unless the commands are on PATH.
- `rails-reviewer`, `rails-security` and `design-reviewer` are skills now; the
  agents of the same names only preload them and turn the edit tools off.
- Removed agents: minitest-runner, component-builder, hotwire-builder (rules
  that only they had moved into their skills), rails-debugger,
  rails-performance, rails-model, rails-jobs, rails-deploy, rails-upgrade.
- rails-minitest rule 14 no longer allows breaking app code or restoring saved
  copies, which had overwritten other agents' edits.

Checked besides the test suites:
- Codex 0.142.5 with a local mock model (the login had expired, so no real
  model): 12 skills listed, session notes delivered, a hand-written migration
  and a Gemfile.lock write refused, raw palette class reported.
- OpenCode 1.19.6 with a real model: found the skills, ran both reviews as
  parallel subagents unprompted, and ran a skill script by its relative path.
- Claude Code: both reviewer agents start with the skill text in context.
