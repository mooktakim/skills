# GitHub Actions

Read this before you write or change the workflow. `templates/ci.yml` is a whole one: take its `choose` and `gate` jobs, and make a job for each command of the list with the project's own setup.

## The workflow

- **`choose`** checks the list and asks `bin/test_areas`: `--base HEAD^1` on a pull request, where GitHub checks out the merge with the base, and `--all` on a push to the main branch, and for a merge queue (`merge_group`). `fetch-depth: 2` brings that parent. Ruby must be on the runner: GitHub's Ubuntu images have it; elsewhere check first, or add a setup step.
- **A job for each command**, with the command's name, and `if: needs.choose.outputs.<name> != 'none'`. The script always writes an output: the tests, `true`, or `none`. So a name that is wrong in the workflow is empty, which runs the job. Written as `!= ''` it would skip the job in every run, and nothing would be red.
- **Give the tests to the shell by the environment** (`env: TESTS:`), never by `${{ }}` inside `run:`. File names come from the change.
- **`CI gate`** is the last job, with `if: always()`, and it needs every other job. It fails when a job failed, was cancelled, or was skipped with something to run.
- To split long tests over several jobs, divide the files in `choose` and give the jobs a matrix. Do this only when one job is too slow: runners wait for each other too.

## Why the gate, and no `paths:`

GitHub says that a job which an `if` skips reports "Success", also when it is a required check. A workflow that `paths:` leaves out reports nothing, so a required check in it waits for ever and blocks the merge. One job that always runs and looks at the others has neither problem, and its name stays the same when the other jobs change.

## The required check

The user changes this in the repository's settings (Rules, or branch protection). Do not change it for them without their word.

- Require `CI gate`, and only that. GitHub offers a check by its name after it has run once.
- GitHub reads a required check from the newest run of a commit. So a workflow that starts on `edited` can hide a green run behind a new one: start on `opened`, `synchronize` and `reopened` only.
- With those events a new base branch starts no run. Change the base first, then push.
- A bypass for admins lets a red change in. When the rule works, suggest to take the bypass out.

## Other CI systems

The script needs only git and Ruby. Use `--json` in place of `--github`, or `--run` in one job, and keep the same rules: one check that always reports, everything on the main branch, and a stop for a file that is not listed.
