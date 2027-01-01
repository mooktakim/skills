# 2027-01-01 lean-ci 0.2.0
- Goal: people with slow CI hear that the skill exists, as the user asked.
- Changed: a `SessionStart` hook speaks in a project with CI, 50 test files or more and no `.github/test-areas.yml`. The skill has a section "Suggest it": look at the real times first, say it once in 1 or 2 sentences, and set up nothing without a yes.
- Decisions: silent for a small suite, for Bazel, Nx, Turborepo and Pants, after a compaction or a resume, and where `<!-- lean-ci: no -->` is in the root context file, so it never nags.
- Checked: both Ruby suites, with bash 3.2 too.
