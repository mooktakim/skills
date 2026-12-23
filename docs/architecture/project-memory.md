# project-memory (retired 2026-12-23)

The `project-memory` plugin kept long-term notes in each project under a protocol: typed notes, an index, an inbox with an approval step, and lessons. It ran from 2026-10-15 to 2026-12-23 in 14 repositories and was retired without a replacement.

**Why it was retired**

- The notes were used, but the protocol was not what made them useful. Agents reached them through links, search and task briefs more than through the index: 15% to 38% of main sessions opened it in the three busiest projects.
- The approval step never ran on its own, so 151 proposals sat in inboxes that agents were told not to trust, and used anyway.
- Fixed note types did not fit every project; ummahgames kept its product docs outside them.
- Nothing showed that the work was better for it.

**What stayed**

- The notes stay in each project. Project rules that lived in the overrides of `docs/MEMORY.md` moved to that project's `AGENTS.md`.
- The work log is separate: see [project-log](project-log.md).
- Context files: `AGENTS.md` holds the content, for every agent, and `CLAUDE.md` is the line `@AGENTS.md` plus any Claude-only rules.

If the idea comes back, start from the user's own definition: a place where the agent keeps what the code cannot show, such as intentions and knowledge, reuses it, and maintains it, organised as each project sees fit.
