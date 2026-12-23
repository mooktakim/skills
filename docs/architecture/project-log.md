---
id: project-log
type: architecture
status: active
summary: project-log plugin - the work log, a separate and independent plugin; user decisions on it
aliases: [project log, docs/log, LOG.md, history log, work log, legacy log migration]
created: 2026-10-24
verified_at: 2026-10-24
citations: [project-log/src/main.rs, project-log/skills/project-log/templates/LOG.md, project-log/skills/project-log/SKILL.md]
links: [architecture/project-memory.md]
---

The work log (`docs/LOG.md` protocol, `docs/log/` entries, legacy history migration) was split out of `project-memory` on 2026-10-24 into its own plugin. `project-memory` was retired on 2026-12-23, and the log stays.

User decisions:
- The log is separate and independent: it depends on no other plugin (2026-12-23).
- Every project gets the log.

**Why:** next sessions should not re-argue this.
**How to apply:** log rules change in `project-log/skills/project-log/templates/LOG.md`, and a project's own rules go in the overrides of its `docs/LOG.md`.
