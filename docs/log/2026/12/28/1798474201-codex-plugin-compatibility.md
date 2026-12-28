# 2026-12-28 Codex plugin compatibility

- Goal: Check the whole marketplace in Codex while keeping a single set of skills for both clients.
- Changed: Separated Rails skill and maintenance stamps in shared temporary storage. Codex receives shared AGENTS.md content when present. Added inline reviewer and command fallbacks. Toolsmith reads Codex session calls on request and keeps weekly snapshots separate. Updated installation guidance and plugin versions.
- Checked: An isolated Codex 0.180.0 profile installed nine plugins and listed eleven skills and 25 hooks. Tested hook behavior with subprocess fixtures and Toolsmith with synthetic sessions. Both Ruby suite runs passed, as did Claude plugin validation.
- Limit: Discovery did not exercise a live model. Automatic instruction loads are not fully visible in the context report.
