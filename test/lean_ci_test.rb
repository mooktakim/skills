# frozen_string_literal: true

require_relative "test_helper"

# lean-ci's test_areas, run as a project's bin/test_areas in a throwaway repo, and the gate of its workflow.
class LeanCiTest < Minitest::Test
  include ScriptTestHelper

  SKILL = File.join(REPO, "lean-ci/skills/lean-ci")
  LIST = <<~YAML
    main: main
    commands:
      unit: echo unit {tests}
      types: echo types
    shared:
      toolchain: &toolchain [ package.json ]
    tests: [ "tests/**/*.test.ts" ]
    areas:
      billing:
        files: [ *toolchain, "src/billing/**", tests/billing/ ]
        run: { unit: [ tests/billing ] }
        also: [ types ]
      search:
        files: [ *toolchain, "src/{search,find}/**", "tests/search/**" ]
        run: { unit: [ "tests/sea*" ] }
      types:
        files: [ tsconfig.json ]
        run: { types: true }
    no_tests: [ "**/*.md", .github/test-areas.yml, bin/test_areas ]
  YAML

  def setup
    super
    install "lean-ci", "test_areas"
    list
    %w[package.json tsconfig.json README.md src/billing/a.ts src/billing/README.md src/search/a.ts src/find/.hidden tests/billing/a.test.ts tests/search/a.test.ts].each { |file| write file, "1" }
    commit
  end

  def list(text = LIST)
    write ".github/test-areas.yml", text
  end

  def areas(*args)
    result = run_script("test_areas", *args, "--json")
    assert_equal 0, result.code, result.err
    JSON.parse(result.out)["areas"]
  end

  def check(text)
    list text
    run_script("test_areas", "--check")
  end

  def test_a_change_runs_only_the_areas_that_list_it_and_those_that_go_with_them
    assert_equal %w[search], areas("src/search/a.ts")
    assert_equal %w[billing types], areas("src/billing/a.ts")
    assert_equal %w[billing search types], areas("package.json")
    assert_equal %w[search], areas("src/find/.hidden"), "braces and hidden files"
    assert_equal %w[billing search types], areas("--all")
  end

  def test_no_tests_wins_over_a_wider_area
    assert_empty areas("src/billing/README.md")
    assert_includes run_script("test_areas", "README.md").out, "This change needs no test."
  end

  def test_it_says_the_commands_with_their_tests
    result = run_script("test_areas", "--json", "package.json")
    assert_equal({ "unit" => %w[tests/billing tests/search], "types" => true }, JSON.parse(result.out)["run"])
    assert_includes run_script("test_areas", "src/search/a.ts").out, "echo unit tests/search"
  end

  def test_it_runs_them_and_fails_when_one_fails
    assert_includes run_script("test_areas", "--run", "src/search/a.ts").out, "\nunit tests/search\n"
    list LIST.sub("echo types", "false")
    result = run_script("test_areas", "--run", "src/billing/a.ts")
    assert_equal 1, result.code
    assert_includes result.err, "Failed: types"
    assert_includes result.out, "\nunit tests/billing\n"
  end

  def test_a_file_in_no_area_stops_it_and_says_how_to_add_it
    write "src/new/a.ts", "1"
    result = run_script("test_areas", "--github", env: { "GITHUB_OUTPUT" => path("out") })
    assert_equal 1, result.code
    assert_includes result.err, "  src/new/a.ts\n"
    assert_includes result.err, "Open .github/test-areas.yml"
    assert_includes result.out, "::error file=src/new/a.ts::"
    refute File.exist?(path("out"))
  end

  def test_the_name_of_a_file_cannot_give_github_a_command
    result = run_script("test_areas", "--github", "x\n::set-env::y", env: { "GITHUB_OUTPUT" => path("out") })
    refute_match(/^::set-env/, result.out)
  end

  def test_with_no_file_it_reads_the_branch_and_what_is_not_committed
    git "checkout", "-q", "-b", "work"
    write "src/search/a.ts", "2"
    commit
    assert_equal %w[search], areas
    write "src/billing/new.ts", "1"
    assert_equal %w[billing search types], areas
    assert_equal 0, run_script("test_areas", cwd: path("src")).code, "from another directory"
  end

  def test_a_file_that_moved_counts_at_both_places_and_one_that_is_gone_stops_nothing
    write "old/a.ts", "words that stay"
    commit
    git "mv", "src/search/a.ts", "src/billing/b.ts"
    FileUtils.rm_rf(path("old"))
    commit
    assert_equal %w[billing search types], areas("--base", "HEAD^1")
  end

  def test_it_stops_when_git_cannot_say_what_changed
    result = run_script("test_areas", "--base", "nothing", "--github", env: { "GITHUB_OUTPUT" => path("out") })
    assert_equal 1, result.code
    refute File.exist?(path("out"))
  end

  def test_github_gets_an_output_for_each_command_also_when_it_has_nothing_to_run
    assert_equal 0, run_script("test_areas", "--github", "src/search/a.ts", env: { "GITHUB_OUTPUT" => path("out") }).code
    assert_equal "areas=[\"search\"]\nunit=tests/search\ntypes=none\n", File.read(path("out"))
  end

  def test_the_check_passes_for_a_right_list_and_finds_each_fault
    assert_equal 0, check(LIST).code, run_script("test_areas", "--check").err
    {
      "src/billing/a.ts is in no area" => LIST.sub('"src/billing/**", ', ""),
      "search: no file has the name src/gone/**/*" => LIST.sub("{search,find}", "{search,find,gone}"),
      "no_tests: no file has the name docs/**/*" => LIST.sub('"**/*.md"', '"**/*.md", "docs/**"'),
      "tests/search/a.test.ts is a test that no area runs" => LIST.sub('run: { unit: [ "tests/sea*" ] }', "run: {}"),
      "tests/billing/a.test.ts runs in more than one area: billing, search" => LIST.sub('"tests/sea*"', "tests"),
      "tests/search/a.test.ts does not run when it changes: search does not list it" => LIST.sub(', "tests/search/**"', "").sub("tsconfig.json", 'tsconfig.json, "tests/search/**"'),
      "search: unit has nothing to run at tests/gone" => LIST.sub('"tests/sea*"', '"tests/sea*", tests/gone')
    }.each do |fault, text|
      result = check(text)
      assert_equal 1, result.code, fault
      assert_includes result.err, "  #{fault}\n"
    end
  end

  def test_a_list_that_it_cannot_read_stops_it_with_the_reason
    {
      "needs quotes" => LIST.sub('"**/*.md"', "**/*.md"),
      "search runs what commands: does not have: unti" => LIST.sub('{ unit: [ "tests/sea*" ] }', "{ unti: [ tests/search ] }"),
      "billing has unknown words: path" => LIST.sub("also:", "path:"),
      "also: names areas that are not there: typse" => LIST.sub("also: [ types ]", "also: [ typse ]"),
      "types takes no tests" => LIST.sub("types: true", "types: [ src ]"),
      "unit takes tests" => LIST.sub("unit: [ tests/billing ]", "unit: true"),
      "commands needs simple names" => LIST.sub("  types: echo types", "  the types: echo types")
    }.each do |reason, text|
      list text
      result = run_script("test_areas", "--all")
      assert_equal 1, result.code, reason
      assert_includes result.err, reason
    end
  end

  def test_the_template_list_is_one_that_the_script_reads
    list File.read(File.join(SKILL, "templates/test-areas.yml"))
    assert_equal %w[billing types], areas("src/billing/a.ts")
  end

  def test_the_workflow_has_a_job_for_each_command_and_the_gate_waits_for_all
    jobs = workflow["jobs"]
    commands = YAML.safe_load(File.read(File.join(SKILL, "templates/test-areas.yml")), aliases: true)["commands"].keys
    assert_equal commands, jobs["choose"]["outputs"].keys
    assert_equal %w[choose] + commands + %w[gate], jobs.keys
    assert_equal jobs.keys - %w[gate], jobs["gate"]["needs"]
    commands.each { |name| assert_equal "${{ needs.choose.outputs.#{name} != 'none' }}", jobs[name]["if"] }
  end

  def test_the_gate_passes_only_when_each_job_passed_or_had_nothing_to_run
    skip "no jq here" unless system("jq --version", out: File::NULL, err: File::NULL)
    assert gate({ "unit" => "success", "types" => "skipped" }), "nothing to run"
    refute gate({ "unit" => "skipped", "types" => "skipped" }), "skipped with tests to run"
    refute gate({ "unit" => "failure", "types" => "skipped" })
    refute gate({ "unit" => "cancelled", "types" => "skipped" })
    refute gate({ "unit" => "skipped", "types" => "skipped" }, choose: "failure", outputs: {})
    refute gate({ "unit" => "success", "typos" => "skipped" }), "a job with no output of its name"
  end

  def replay(*args)
    out, err, status = Open3.capture3(ruby_bin, File.join(SKILL, "scripts/replay"), *args, chdir: @dir)
    Result.new(out, err, status)
  end

  def test_replay_says_what_share_of_the_tests_each_past_change_would_have_run
    write "src/search/a.ts", "2"
    commit "search"
    write "README.md", "2"
    commit "words"
    write "times.json", '{"tests/billing/a.test.ts": 3, "tests/search/a.test.ts": 1}'

    result = replay("2", "--times", "times.json")
    assert_equal 0, result.code, result.err
    assert_match(/unit  25%  search  \| search$/, result.out)
    assert_match(/unit   0%    \| words$/, result.out)
    assert_match(/^  unit +12%   \(none in 1 of them\)$/, result.out)
    assert_match(/unit  50%  search/, replay("2").out, "with no times each test file counts as 1")
  end

  def test_replay_names_what_runs_everything_and_what_is_not_listed
    write "package.json", "2"
    write "src/new.ts", "1"
    commit "wide"
    FileUtils.mkdir_p(path("gone"))
    write "gone/a.ts", "1"
    commit "gone"
    FileUtils.rm_rf(path("gone"))
    commit "tidy"

    out = replay("3").out
    assert_match(/every test  NOT LISTED: src\/new\.ts  \| wide$/, out)
    refute_includes out, "gone/a.ts", "a file that is gone is no gap"
    assert_match(/by themselves, in these changes:\n  1 times  package\.json\n\z/, out, "and not the file beside it")
  end

  def test_replay_stops_with_a_reason
    assert_includes replay("many").err, "Usage: replay"
    write "times.json", '{"other/a.ts": 1}'
    assert_includes replay("--times", "times.json").err, "No file of the project is in the times"
    FileUtils.rm(path("bin/test_areas"))
    assert_includes replay.err, "Run it where bin/test_areas"
  end

  def workflow
    YAML.safe_load(File.read(File.join(SKILL, "templates/ci.yml")), aliases: true)
  end

  def gate(results, choose: "success", outputs: { "unit" => "tests/a", "types" => "none" })
    needs = { "choose" => { "result" => choose, "outputs" => outputs } }.merge(results.map { |job, result| [job, { "result" => result, "outputs" => {} }] }.to_h)
    _out, err, status = Open3.capture3({ "NEEDS" => JSON.generate(needs) }, bash_bin, "-e", "-c", workflow.dig("jobs", "gate", "steps", 0, "run"), chdir: @dir)
    assert_empty err
    status.success?
  end
end
