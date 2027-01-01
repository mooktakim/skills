# 2027-01-01 lean-ci 0.1.0
- Goal: a skill, for any language, that makes CI run only what a change can break, from one explicit list.
- Changed: new plugin `lean-ci`: the skill (set up, and check a list that is there), `scripts/test_areas` (Ruby 2.6, copied into projects as `bin/test_areas`), templates for `.github/test-areas.yml` and a GitHub Actions workflow with a gate, 2 references, `test/lean_ci_test.rb`.
- Decisions:
  - Our own small script and not an action such as `dorny/paths-filter`: a person's own computer asks it too, so an agent meets the stop before a push.
  - An output with nothing to run is the word `none`, never empty. GitHub counts a skipped job as passed, so a wrong name in the workflow must run the job and not skip it.
  - The check of the list runs in the job that chooses, every time, because any new file or test can make the list wrong.
- Checked: both Ruby suites; 7 faults put in the script and the workflow, each found by a test; on a project of 5,677 files the script gave the same areas as that project's own tool for 66 files, and `--check` took about 1 second.
- Open questions: no project has been set up with the skill itself yet.
