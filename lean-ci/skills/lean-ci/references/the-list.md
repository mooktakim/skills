# The list

Read this before you plan or change the areas of `.github/test-areas.yml`.

## Its parts

| Key | What it is |
|---|---|
| `main` | the branch that a change is compared with, `origin/main` when it is not said |
| `commands` | how each kind of test runs. `{tests}` becomes the folders and files to run; a command without it takes none. The name is also the name of the output and of the job in CI |
| `shared` | named lines that several areas use, by YAML anchors |
| `tests` | patterns that say what a test file is, so that `--check` finds one that no area runs |
| `areas` | `files` (patterns), `run` (for each command: folders or files, or `true`), and `also` (areas that run whenever this one does, for short checks) |
| `no_tests` | files that run nothing, whatever areas list them too |

Patterns are those of a shell: `*` stays in one folder, `**/` goes through folders, `{a,b}` is either, and `src/billing/` or `src/billing/**` is all that is in it. A pattern that starts with `*` needs quotes. The script sees only the files under its own project, so in a monorepo with one list for each project a change outside them is not seen: put the list at the top there.

## Record it

The best source is the suite itself. Run it once and keep, for each test file, the project's files that it executed and how long it took. Do it in a scratch copy, with no change to the project.

- **Ruby:** the standard library's `Coverage`. Call `Coverage.setup(lines: true)` and `Coverage.resume` before the app loads, load the app whole, and take `Coverage.result(stop: false, clear: true)` around each test, for example with a module put before `Minitest::Test#run`. Templates are not in it: in Rails, subscribe to `render_template`, `render_partial` and the others of `action_view`.
- **Python:** `pytest --cov --cov-context=test`, then read the contexts from the coverage data.
- **JavaScript:** run the suite one test file at a time with coverage on, or ask the runner what a file is related to (`vitest related`, `jest --findRelatedTests`).
- **Anything else:** one test file at a time under the language's coverage tool, or a list of the files that the process opens.

Write the seconds of each test file to a JSON map for `scripts/replay`.

A record shows what ran, and not all that a test stands on. It misses:

- files that are read and not executed: fixtures, data, documents, stylesheets, config;
- what runs while the app starts, and in another process: a browser's JavaScript, a tool that the test starts;
- what a test would notice by a missing file, or a list of files.

It also shows too much: a sign-in or a shared page frame is in every browser test. Do not list those in each area. Give them an area of their own with the tests that prove them, and write the risk down.

So go on with the search below, and keep the review of the gaps: in a real project it found 10 after a good record.

## Find what a test stands on

For each area:

1. Follow the imports and requires of its tests, to the end: helpers, setup files, shared modules, and what those load.
2. Search the tests, and the tools that they start, for paths and globs: fixtures, data, documents, config, generated files. A test may read a document, a changelog or another part's source.
3. Search the other way: for each file in the area's folders, who else names it?
4. Where it is cheap, run one test file and write down every file that the process opens (`strace -f -e trace=openat`, `opensnoop`), then compare.

## Make the areas

- Start from the parts that people change apart: a feature, an app, a package, a game. Give each a folder of tests, and name the folder in `run`, so a new test there needs no new line.
- Give a slow test that few files can break an area of its own (a check of every recording, a tool's own tests).
- Put short checks that several parts need in one area, and name it in their `also`.
- A test that needs 2 parts belongs to neither. Put it in an area of its own that lists both.
- Lint, type checks and security scans that read everything and are fast can run for each change, outside the list. Scans of outside packages find faults that others published: run them when a package changes, and on a schedule.

## Shared code

One shared file can bring back the full run. In order of preference:

1. **Move it.** A helper, fixture or setting that only one part uses goes in that part's folder.
2. **Split it.** A file with something for each part becomes one file for each.
3. **Version it.** Where many parts stand on one library in the same repository, keep each release in a folder that never changes once it has landed, with its own packages and build. A new release runs the library's tests, and those of a part when that part moves to it. A check in CI must refuse a change to a released folder. This costs real work: it fits many parts that change apart, and not two apps and a utility file.
4. **Let it run them all**, when it changes rarely and can break every part: a lock file, the language's version. Say so in the plan.
5. **Let one part stand for the rest**, and accept that the full run on the main branch finds the others. Write the risk down.

Ask the user between 3, 4 and 5: it is their risk.

## Mistakes that are easy to make

- **The first list runs every part for a change to one.** Check it with a file from one part before you show it.
- **The helper in the shared folder is not listed** in the areas that load it. This is the most common gap.
- **A test searches for files that have moved**, finds none, and passes. Give each such test an assertion that it found something.
- **A dead name inside braces** (`{a,b,gone}`): the line still fits, so nobody sees it. `--check` looks at each name.
- **`**/*.md` in `no_tests`**, while a test reads one of those documents, or a page shows it.
- **Notes inside a part's folder** run the whole part. `no_tests` wins over the wider area.
- **The list's own check runs only with some areas.** A new file or test anywhere can make the list wrong, so `--check` runs in the job that chooses, each time.
