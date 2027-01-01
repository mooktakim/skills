# 2027-01-01 lean-ci 0.4.0
- Goal: fold in what the first setup of a real project taught: a Rails app with about 3,800 unit and 300 browser tests.
- Changed:
  - `scripts/replay`: replays past changes against a draft of the list, weighed by the time of each test file. The agent had written this itself, and loaded `test_areas` with a trick; `test_areas` can now be loaded.
  - The survey records which files each test executes, drafts the list in a scratch copy, compares and replays. The plan says what the list saves, as an estimate.
  - Two forms of the workflow: jobs that `choose` starts, or the project's own jobs that choose for themselves, for a few shared machines.
  - The template and the reference say that Ruby must be on the path first: the first CI run failed for that.
- Checked: both Ruby suites; `replay` on that project gives the agent's own result within 3 points, in 10 seconds.
- Found: the review of the gaps found 10 after a good record, so both stay.
