# GitHub Actions

Read this before you write or change the workflow. `templates/ci.yml` is a whole one: take its `choose` and `gate` jobs, and make a job for each command of the list with the project's own setup.

## Which form

| | Jobs that `choose` starts | Jobs that choose for themselves |
|---|---|---|
| How | `choose`, a job for each command, `CI gate` (`templates/ci.yml`) | the project's jobs stay; each asks the list in an early step, and its later steps have the `if` |
| Best when | machines are free at once, as GitHub's own are, at least for the short jobs (below) | few machines are shared, and GitHub's own cannot be used |
| Required check | `CI gate` alone | each of those jobs: they always run and report |

### Short jobs on GitHub's own machines

On self-hosted machines, suggest to run the jobs that work for a few seconds, `choose` and `CI gate` above all, on GitHub's own (`runs-on: ubuntu-24.04`), and keep the long ones on the project's. With `choose` and the gate there too, a run queues 3 times: for the choice, for the tests and for the gate. In one project with 4 shared slots, `choose` waited 7 minutes and the gate 4, on average, to work for under a minute each; on GitHub's machine `choose` began after 2 seconds.

- **Measure the wait first**: `created_at` to `started_at` of each job, in `gh api repos/{owner}/{repo}/actions/runs/RUN/jobs`. Without a wait, leave the jobs where they are.
- **It is the user's decision.** In a private repository it uses the plan's minutes, and each job counts as a whole minute at least. In a public one it is free. Some projects keep all CI on their own machines on purpose.
- **Check what the job needs there**: Ruby for `bin/test_areas`, the tools of its other steps, and no secret, file or network that only the project's machine has.
- **Only what is short and needs little setup.** A quick lint that first installs every package is not short.
- The names of the jobs stay, so the required check stays too. Where a test or a document says which machine runs a job, change it in the same commit.

The second form, in a job that exists already:

```yaml
      # After the step that sets Ruby up, if the machine has none.
      - name: Choose the tests
        id: areas
        run: |
          bin/test_areas --check
          bin/test_areas ${{ github.event_name == 'pull_request' && '--base HEAD^1' || '--all' }} --github
      - name: Run the tests
        if: ${{ steps.areas.outputs.unit != 'none' }}
        env:
          TESTS: ${{ steps.areas.outputs.unit }}
        run: |
          read -ra tests <<< "$TESTS"
          npx vitest run "${tests[@]}"
```

Put the `if` on the steps and never on the job, and on costly setup steps too. The checkout needs `fetch-depth: 2` or more.

## The workflow

- **`choose`** checks the list and asks `bin/test_areas`: `--base HEAD^1` on a pull request, where GitHub checks out the merge with the base, and `--all` on a push to the main branch, and for a merge queue (`merge_group`). `fetch-depth: 2` brings that parent. **Ruby must be on the path before this step.** GitHub's own Ubuntu machines have it. On a self-hosted machine or in a container, look at the workflow that is there: if it sets Ruby up in a step, `bin/test_areas` goes after that step, or the first run fails with `ruby: No such file or directory`.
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
