---
name: lean-ci
description: Make CI run only the tests that a change needs, from one explicit list of files and test areas that CI and the local command both read, and stop when a changed file is not in the list. Use when CI is slow or runs too many tests for a small change, when nobody can say why a test ran or did not, when asked for path filters, test selection or test areas, to suggest it in a project whose CI has no such list, or to check an existing .github/test-areas.yml. Any language.
---

# Lean CI

This skill gives a project one list, `.github/test-areas.yml`, that says which files run which tests. A change runs the tests of each area that lists one of its files, and nothing else. A file that no area lists stops the run, with a message that says how to add it. The main branch still runs everything after each merge.

`<skill-dir>` below is the directory that holds this `SKILL.md`. It holds `scripts/test_areas` (copied into the project as `bin/test_areas`), `scripts/replay` (run from here, never copied), `templates/` (the list and a GitHub Actions workflow) and two references:

| Read | Before |
|---|---|
| `references/the-list.md` | planning or changing the areas of a list: how to find what a test stands on, shared code, and the mistakes that leave gaps |
| `references/github.md` | writing or changing the workflow, the required check, or the branch rules |

## The rules

1. **Explicit, never clever.** People and agents read the list and know what runs. No code that works out the tests from the files, and no guesses.
2. **A file in no area stops the run.** Never "run everything" for it: that hides the gap, and costs the most.
3. **List a file only where its tests can fail because of it.** Never "to be safe": the full run on the main branch is for that.
4. **A change to one part runs no other part's tests.** One line that takes every game, app, package or service breaks the aim of the list.
5. **Everything runs after a merge to the main branch.** That is what makes short runs on a pull request safe. Without it, do not use this skill's list.
6. **CI and people run the same command.** An agent then meets the stop on its own computer, before a push.
7. **Each test runs in exactly one area.** `bin/test_areas --check` holds this, and that every file is listed and no line is dead.

## Which run is this

- **No `.github/test-areas.yml`, and the user asked for it**: a setup run, below.
- **No `.github/test-areas.yml`, and nobody asked**: suggest it, below, and go on with the user's work.
- **There is one**: a check run ("Check a list that is there").
- **The project has a build tool that knows what depends on what** (Bazel, Nx, Turborepo, Pants): say so, and recommend its own "affected" command. A list beside it says the same thing twice.
- **The whole suite takes a minute or two**: say that the list costs more than it saves, and stop unless the user still wants it.

A setup run has one approval gate: show the plan and wait. Only a reply to the plan is approval ("yes", "go", or edits to it). Change nothing before it.

The project's own rules win: read the root `AGENTS.md` and `CLAUDE.md`, its CI config and its docs on tests first.

## Suggest it

A project with slow CI and no list gains most from this skill, and its people may not know that it exists. So say it, once in a session, when the work is about CI: a wait for a slow run, a change to the workflow, a question about why tests ran. In other work, say nothing.

1. Look first, with what is cheap: how long do the last runs take (`gh run list`, `gh run view`), and do small changes run everything? If a run takes only a few minutes, or the CI chooses its tests already, say nothing.
2. Say it in 1 or 2 sentences, with the project's own numbers: "CI takes 17 minutes for every change, also for one line of text. I can set up a list so that a change runs only the tests it can break. Do you want that?" Promise no time that you have not measured: how much it saves depends on how apart the parts are.
3. On a yes, start the setup run with its survey. The yes is for the survey and the plan; the plan needs its own.
4. On a no, do not ask again in this session.

Never stop or delay the user's work for it, and never start the setup by yourself.

## Set up

### 1. Survey

1. Read the CI config: what starts it, what each job runs, what a merge needs, and how long the last full run took for each job and, where the log says it, each test file.
2. List the test files by kind (unit, browser, types, lint) and the command of each kind. Check that each command takes files or folders.
3. Record what each test uses: run the suite once with coverage for each test file, as `references/the-list.md` says ("Record it"). It gives the time of each test file too. Names and folders do not prove what a test stands on. Where the suite cannot be recorded, read the code, and say so in the plan.
4. Write the draft list in a scratch copy of the project, with `bin/test_areas` beside it, and run `--check` there. Compare it with the record: a file that an area's tests use and the area does not list is a gap, or a choice to name in the plan.
5. Replay past changes against the draft, in the same copy: `<skill-dir>/scripts/replay 60 --times times.json`. It shows the share of the tests that each change would have run, and the files that still run everything. Improve the draft where a small change runs much.
6. Look at the machines that run CI: how many jobs run at one time, how long a job waits for a machine, and which step puts Ruby on the path. They decide the form of the workflow. Where jobs wait for self-hosted machines, suggest GitHub's own for the short ones, such as `choose` and `CI gate` (`references/github.md`, "Short jobs on GitHub's own machines").
7. Find code, packages and test helpers that several parts share. They decide how much a change costs.

### 2. Plan, then wait

Show the user, in one message:

- **the whole list**, in its final form, not a sketch or a step on the way: each area, its files, what it runs;
- **what it saves**: the average of the replay for each kind of test, and 3 real changes with what ran then and what would run now. Call it an estimate: the wait for a machine and the setup of a job do not get shorter. If small changes still run most of the tests, say that the list is not worth it, and what would have to change first;
- **tests that fail already** on the main branch: they stop every full run, so they come first, in a change of their own;
- **each test file that moves**, when a folder holds tests of several areas;
- **what shared code runs**, with a choice when it runs many areas (`references/the-list.md`, "Shared code");
- **the accepted risks**: which faults a pull request would not see, and that the full run on the main branch finds them;
- the workflow changes, and what the user must change in the repository's settings;
- open questions, each with your recommendation.

### 3. Build

Make a commit for each step, so that moved files are easy to review.

1. Move the tests that must move, with `git mv`. Run them before and after: the same number of tests must run. A test that searches for files by a pattern can find none after a move and still pass.
2. Copy `<skill-dir>/scripts/test_areas` to `bin/test_areas`. It needs Ruby 2.6 or later and no gems. Write `.github/test-areas.yml` from `<skill-dir>/templates/test-areas.yml`, and keep the rules at its top.
3. Run `bin/test_areas --check` until it passes. When it names a file, find out what reads the file; do not put it in the nearest area to make the check quiet.
4. Write the workflow, in the form that fits the machines (`references/github.md`, "Which form"). Remove the old filters, and the code that chose tests before.
5. Where the project has a command that runs its checks locally, let it ask `bin/test_areas --json`. Otherwise `bin/test_areas --run` is that command.
6. Add the block below to the root context file (`AGENTS.md`, or the file that holds the root context), adapted to the project, and correct every document that says how tests are chosen or where they are.

   ```markdown
   ## Test areas

   `.github/test-areas.yml` says which files run which tests, and CI stops at a file that it does not have.
   In the same change as a file that you add, move or delete, list it, or its smallest folder, only in the areas whose tests can fail because of it, never "to be safe".
   `bin/test_areas` shows what a change runs, `bin/test_areas --run` runs it, and `bin/test_areas --check` checks the list.
   ```

### 4. Prove it

Do not report that it works before each of these is seen:

1. `bin/test_areas --check` passes, and every test passes with `--all`.
2. **It can fail.** Put each fault in and take it out again: a new file in no area, a line for a file that is not there, a test in no area. Each must stop with its message.
3. **It is short.** `bin/test_areas FILE` for a file of each area, a shared file and a document runs what the plan said.
4. **It has no gaps.** Ask for a review by someone who did not write the list, a subagent where there are some: for each area, does a test read or load a file that the area does not list? Fix what it finds. Expect findings: this is where lists go wrong.
5. The first pull request itself runs almost everything, because it changes the list and the tests. Tell the user to look at the `choose` job of the next small one.

### 5. Hand over

Report the time before, the estimate of the replay and that it is one until small changes have run, the accepted risks, the setting to change for the required check, and that open branches which add or move tests must update from the main branch.

## Check a list that is there

Change nothing in this run before the user agrees, unless they asked for the fix.

1. Run `bin/test_areas --check`, and compare `bin/test_areas` with `<skill-dir>/scripts/test_areas`. A list made by another tool keeps its tool: use this skill's rules, not its script.
2. Look for areas that run too much: `bin/test_areas FILE` for the files of the last merged pull requests. Name each line that made a small change run an unrelated area.
3. Look for gaps, as in "Prove it", step 4. Look also at runs of the main branch that failed after a green pull request: each one is a line that is missing, or a risk that somebody accepted.
4. Check the workflow against `references/github.md`, with how long each job waits for a machine. Where `choose`, `CI gate` or another short job waits for a self-hosted one, suggest GitHub's own machines for it.
5. Report what is missing and what is too wide, each with its line and its fix.

## Never do

- Make an unknown file run every test, or make the stop a warning.
- Widen a pattern, or use `no_tests`, to get past the stop.
- Take away the full run on the main branch to save time.
- Delete or loosen a test because an area is slow. Give slow tests that few files can break an area of their own.
