# project-memory retired

The `project-memory` plugin is removed, with no replacement. The fifth field
review (2026-12-23) asked whether it was useful, and the user decided to
retire it: the reasons are in `docs/architecture/project-memory.md`.
`project-log` stays, separate and independent.

- Removed: the plugin directory, its tests and CI step, its marketplace and
  README rows, and this repository's `docs/MEMORY.md` and `docs/INDEX.md`.
- `project-log` 0.1.1: the date and scan code it only shared with
  project-memory is gone; `project-log lint` checks the same things.
- `capture` 0.5.0 no longer routes facts to a project-memory inbox.
- `rails-design-system` 0.21.3 and `toolsmith` 0.7.1: wording only.
- 13 other projects lost the protocol section, `docs/MEMORY.md` and
  `docs/INDEX.md`. Their notes stay where they were, and project rules that
  lived in the overrides moved to each `AGENTS.md`.

Checked: the full suite on current Ruby and on the system Ruby 2.6 with bash
3.2, `cargo test` in project-log, and `claude plugin validate`.
