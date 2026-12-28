# 2026-12-28 Codex command paths

- Goal: Run installed Toolsmith and Project Log commands without shell configuration.
- Changed: Codex receives absolute executable paths in Toolsmith lists, reminders and refusals. Its command filter and adoption counts handle those paths. Project Log advertises lint at session start. Rails Minitest accepts the path from Toolsmith. Claude Code keeps its command names and PATH checks.
- Failed / dead ends: Both installed commands failed on first use because Cargo could not write in the sandboxed plugin cache. The shims now use private temporary build directories for Codex installs and read-only roots, preserving target overrides.
- Checked: Both Ruby suites passed, including paths with spaces. Validated the marketplace and three plugins. Ran the installed check command against the installed log linter in a temporary Codex profile.
