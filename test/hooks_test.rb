# frozen_string_literal: true

require_relative "test_helper"

# The plugins' hook scripts, run the way Claude Code runs them: with
# CLAUDE_PROJECT_DIR, CLAUDE_PLUGIN_ROOT, and CLAUDE_PLUGIN_DATA set, from
# whatever directory the session happens to be in.
class HooksTest < Minitest::Test
  include ScriptTestHelper

  def setup
    super
    @data = Dir.mktmpdir("plugin-data")
  end

  def teardown
    super
    FileUtils.rm_rf(@data)
  end

  def plugin_env(plugin)
    # TMPDIR holds the plugins' shared list of Rails apps (hooks/rails-apps.sh).
    { "CLAUDE_PROJECT_DIR" => @dir, "CLAUDE_PLUGIN_ROOT" => File.join(REPO, plugin), "CLAUDE_PLUGIN_DATA" => @data, "TMPDIR" => @data }
  end

  def hook(plugin, script, *args, stdin: "", cwd: @dir, env: {})
    run_bash File.join(REPO, plugin, "hooks", script), *args, stdin: stdin, cwd: cwd, env: plugin_env(plugin).merge(env)
  end

  def system_message(result)
    JSON.parse(result.out)["systemMessage"]
  end

  # The hooks act only for Rails apps (hooks/rails-apps.sh): a directory whose
  # config/application.rb defines a Rails::Application.
  def rails_config(app = "")
    write "#{app}config/application.rb", "module App\n  class Application < Rails::Application\n  end\nend\n"
  end

  # Every app a test copies a plugin script into is a Rails app.
  def install(plugin, script, app = "")
    super
    rails_config(app)
  end

  def design_app
    rails_config
    write "docs/design-system/README.md", "# Design system\n"
    write "app/views/x/a.html.erb", %(<p class="bg-surface">ok</p>\n)
    FileUtils.mkdir_p(path("docs/sub"))
    commit "init"
  end

  # -- enforce.sh: the plugin-shipped design hooks --------------------------

  def test_enforce_runs_the_plugins_copy_from_a_subfolder_with_no_bin_copy
    design_app
    append "app/views/x/a.html.erb", %(<p class="bg-red-600">edit</p>\n)
    edit = hook("rails-design-system", "enforce.sh", "--hook", stdin: hook_json(path("app/views/x/a.html.erb")), cwd: path("docs/sub"))
    assert_equal 2, edit.code
    assert_includes edit.err, "app/views/x/a.html.erb:2:"
    turn_end = hook("rails-design-system", "enforce.sh", "--stop", stdin: '{"stop_hook_active": false}', cwd: path("docs/sub"))
    assert_equal 2, turn_end.code
  end

  def test_enforce_caches_the_ruby_binary_and_recovers_from_a_stale_cache
    design_app
    hook("rails-design-system", "enforce.sh", "--stop", stdin: "{}")
    cache = Dir.glob(File.join(@data, "ruby-*")).first
    assert cache, "the resolved Ruby path is cached"
    assert File.executable?(File.read(cache))
    File.write(cache, "/nonexistent/ruby")
    append "app/views/x/a.html.erb", %(<p class="bg-red-600">edit</p>\n)
    assert_equal 2, hook("rails-design-system", "enforce.sh", "--stop", stdin: "{}").code
    refute_equal "/nonexistent/ruby", File.read(cache)
  end

  def test_enforce_checks_view_files_a_shell_command_changed
    design_app
    bash = ->(command) { hook("rails-design-system", "enforce.sh", "--bash", stdin: JSON.generate("tool_input" => { "command" => command })) }
    assert_equal 0, bash.call("sed -i '' 's/ok/fine/' app/views/x/a.html.erb").code, "a clean change"
    append "app/views/x/a.html.erb", %(<p class="bg-red-600">edit</p>\n)
    result = bash.call("toolsmith-text-replace <<'EOF'\n@@ app/views/x/a.html.erb\n-a\n+b\nEOF")
    assert_equal 2, result.code
    assert_includes result.err, "app/views/x/a.html.erb:2:"
    assert_equal 2, bash.call("cd app/views/x && perl -pi -e 's/a/b/' a.html.erb").code, "named by file name"
    assert_equal 0, bash.call("git status && bin/rails test").code, "a command that names no changed view"
  end

  def test_block_names_only_the_rule_a_finding_breaks
    design_app
    write "docs/design-system/audit-rules", "Money with a currency prefix :: AED \\d\n"
    commit "rules"
    append "app/views/x/a.html.erb", %(<p class="text-primary">AED 5</p>\n)
    result = hook("rails-design-system", "enforce.sh", "--stop", stdin: "{}")
    assert_equal 2, result.code
    assert_includes result.err, "[rule: Money with a currency prefix]"
    refute_includes result.err, "Untagged lines"
  end

  # A Rails app inside a larger repository (rihlo/studio, runner/hub), with the
  # session opened at the repository top.
  def test_design_hooks_work_for_an_app_below_the_project
    write "web/docs/design-system/README.md", "# Design system\n"
    write "web/app/views/x/a.html.erb", %(<p class="bg-gray-100">old drift</p>\n)
    install "rails-design-system", "audit_design", "web/"
    write ".github/workflows/web.yml", "run: web/bin/audit_design --strict\n"
    commit "init"
    append "web/app/views/x/a.html.erb", %(<p class="bg-red-600">new</p>\n)

    stop = hook("rails-design-system", "enforce.sh", "--stop", stdin: "{}")
    assert_equal 2, stop.code, "a changed tracked file is checked"
    assert_includes stop.err, "app/views/x/a.html.erb:2:"
    refute_includes stop.err, ":1:", "committed drift is not reported as new"
    edit = hook("rails-design-system", "enforce.sh", "--hook", stdin: hook_json(path("web/app/views/x/a.html.erb")))
    assert_equal 2, edit.code
    refute_includes edit.err, ":1:"
    assert_equal 2, hook("rails-design-system", "enforce.sh", "--bash", stdin: JSON.generate("tool_input" => { "command" => "sed -i '' x web/app/views/x/a.html.erb" })).code
    refute_nil hook("rails-design-system", "reviewer-context.sh").out[/design-reviewer/]

    message = system_message(hook("rails-design-system", "maintenance-nudge.sh"))
    assert_includes message, "web/: bin/audit_design reports 2 finding(s)"
    refute_includes message, "not run in CI", "CI at the repository top counts"
  end

  # hooks/rails-apps.sh, the list of Rails apps every Rails plugin shares.
  RAILS_PLUGINS = %w[rails-context rails-design-system rails-generators rails-hotwire rails-minitest rails-specialists rails-view-component].freeze

  def rails_apps(*args, dir: @dir)
    script = File.join(REPO, "rails-context/hooks/rails-apps.sh")
    out = run_bash("-c", %(. "$1" && shift && rails_apps "$@"), "_", script, dir, *args, env: { "TMPDIR" => @data }).out
    out.split("\n").map { |app| app == dir ? "." : app.delete_prefix("#{dir}/") }
  end

  def rails_app_of(input)
    script = File.join(REPO, "rails-context/hooks/rails-apps.sh")
    out = run_bash("-c", %(. "$1" && rails_app_of "$2" "$(rails_apps "$3")"), "_", script, JSON.generate(input), @dir,
                   env: { "TMPDIR" => @data, "CLAUDE_PROJECT_DIR" => @dir }).out.chomp
    out.empty? ? nil : out.delete_prefix("#{@dir}/")
  end

  def test_rails_apps_copies_are_identical_in_every_rails_plugin
    copy = File.read(File.join(REPO, "rails-context/hooks/rails-apps.sh"))
    RAILS_PLUGINS.each do |plugin|
      assert_equal copy, File.read(File.join(REPO, plugin, "hooks/rails-apps.sh")), "#{plugin}/hooks/rails-apps.sh differs from rails-context's: change all of them together"
    end
  end

  def rails_layout
    ["web/", "apps/server/", "a/b/c/d/e/", "web/engines/inner/", "gem/test/dummy/", "node_modules/pkg/", ".hidden/app/", "ignored/app/",
     "sp ace/app/"].each { |app| rails_config(app) }
    write "notrails/config/application.rb", "# not a Rails app\n"
    write ".gitignore", "ignored/\n"
    File.symlink(path(".hidden/app"), path("studio"))
    File.symlink(path(".hidden/app"), path("apps/linked"))
  end

  def test_rails_apps_finds_every_app_git_sees_at_any_depth
    rails_layout
    assert_equal ["a/b/c/d/e", "apps/server", "sp ace/app", "studio", "web"], rails_apps("fresh"),
                 "any depth and a symlinked app one level down; not inside an app, an engine's dummy app, node_modules, hidden or ignored, " \
                 "without Rails::Application, or through a deeper symlink"
    rails_config
    assert_equal ["."], rails_apps("fresh"), "an app at the project directory holds the others"
  end

  def test_rails_apps_without_git_skips_dependency_and_hidden_directories
    outside = File.realpath(Dir.mktmpdir("no-git"))
    %w[web/ node_modules/pkg/ .hidden/app/ apps/server/ apps/server/test/dummy/].each do |app|
      FileUtils.mkdir_p(File.join(outside, app, "config"))
      File.write(File.join(outside, app, "config/application.rb"), "class A < Rails::Application; end\n")
    end
    assert_equal %w[apps/server web], rails_apps("fresh", dir: outside)
    %w[repo/ group/repo/ group/worktree/].each do |app|
      FileUtils.mkdir_p(File.join(outside, app, "config"))
      File.write(File.join(outside, app, "config/application.rb"), "class A < Rails::Application; end\n")
    end
    FileUtils.mkdir_p(File.join(outside, "repo/.git"))
    FileUtils.mkdir_p(File.join(outside, "group/repo/.git"))
    File.write(File.join(outside, "group/worktree/.git"), "gitdir: /elsewhere\n")
    assert_equal %w[apps/server web], rails_apps("fresh", dir: outside),
                 "a folder that holds other git repositories (a repository or a worktree) does not search inside them"
  ensure
    FileUtils.rm_rf(outside)
  end

  def test_rails_apps_keeps_one_list_until_an_app_may_have_changed
    rails_config "web/"
    assert_equal ["web"], rails_apps("fresh")
    assert_equal 1, Dir.glob(File.join(@data, "claude-rails-apps/*")).size, "one shared list for the project"
    rails_config "api/"
    assert_equal ["web"], rails_apps, "other hooks use the list"
    assert_equal ["web"], rails_apps(JSON.generate("tool_input" => { "command" => "git status" }))
    assert_equal %w[api web], rails_apps(JSON.generate("tool_input" => { "command" => "rails new api" })),
                 "a call that may create an app searches again"
    assert_empty Dir.glob(File.join(@data, "claude-rails-apps/*")), "and drops the list, so the next hook searches after it ran"
    assert_equal %w[api web], rails_apps
    FileUtils.rm_rf(path("web"))
    assert_equal ["api"], rails_apps, "an app that is gone is left out"
    assert_equal %w[api], rails_apps(JSON.generate("tool_input" => { "file_path" => path("x/config/application.rb") }))
  end

  def test_rails_app_of_names_the_app_a_tool_call_works_in
    rails_layout
    rails_apps "fresh"
    assert_equal "apps/server", rails_app_of("tool_input" => { "file_path" => path("apps/server/app/models/user.rb") })
    assert_equal "web", rails_app_of("cwd" => path("web"), "tool_input" => { "file_path" => "app/models/user.rb" }), "relative to the cwd"
    assert_nil rails_app_of("tool_input" => { "file_path" => path("lib/x.rb") }), "a file outside every app"
    assert_equal "web", rails_app_of("cwd" => path("web/app"), "tool_input" => { "command" => "ls" }), "a command run in an app"
    { "cd web && bin/rails generate model Post" => "web", "cat web/app/x.rb" => "web", "ls ./apps/server/db" => "apps/server",
      "cat #{path('a/b/c/d/e/Gemfile')}" => "a/b/c/d/e", "ls myweb/x" => nil, "git status" => nil }.each do |command, app|
      result = rails_app_of("cwd" => @dir, "tool_input" => { "command" => command })
      app ? assert_equal(app, result, command) : assert_nil(result, command)
    end
  end

  def test_design_and_context_hooks_work_for_an_app_two_levels_down
    write "apps/server/docs/design-system/README.md", "# Design system\n"
    write "apps/server/app/views/x/a.html.erb", %(<p class="bg-surface">ok</p>\n)
    install "rails-context", "audit_context", "apps/server/"
    write "apps/server/app/models/CLAUDE.md", "# models\n"
    write "apps/server/app/models/user.rb", "class User; end\n"
    commit "init"

    append "apps/server/app/views/x/a.html.erb", %(<p class="bg-red-600">new</p>\n)
    stop = hook("rails-design-system", "enforce.sh", "--stop", stdin: "{}")
    assert_equal 2, stop.code
    assert_includes stop.err, "app/views/x/a.html.erb:2:"
    refute_nil hook("rails-design-system", "reviewer-context.sh").out[/design-reviewer/]

    context = injected(tool_call("Bash", { "command" => "cat apps/server/app/models/user.rb" }))
    assert_includes context, "Contents of #{@dir}/apps/server/app/models/CLAUDE.md:\n\n# models"
  end

  # Codex: apply_patch names the files in its patch, and no CLAUDE_* variable but
  # the plugin ones is set; the hook runs in the session's directory.
  def patch_json(*files, session: "s1")
    patch = "*** Begin Patch\n#{files.map { |file| "*** #{File.exist?(path(file)) ? 'Update' : 'Add'} File: #{file}\n+x\n" }.join}*** End Patch\n"
    JSON.generate("session_id" => session, "cwd" => @dir, "tool_name" => "apply_patch", "tool_input" => { "command" => patch })
  end

  CODEX = { "CLAUDE_PROJECT_DIR" => nil }.freeze

  def test_enforce_checks_the_files_of_a_codex_patch
    design_app
    append "app/views/x/a.html.erb", %(<p class="bg-red-600">edit</p>\n)
    write "app/views/x/b.html.erb", %(<p class="bg-red-600">other work</p>\n)
    edit = hook("rails-design-system", "enforce.sh", "--hook", stdin: patch_json("app/views/x/a.html.erb"), env: CODEX)
    assert_equal 2, edit.code
    assert_includes edit.err, "app/views/x/a.html.erb:2:"
    refute_includes edit.err, "b.html.erb"
  end

  def test_guard_reads_the_files_of_a_codex_patch
    rails_app
    result = hook("rails-generators", "guard.sh", stdin: patch_json("app/models/post.rb", "db/migrate/20261009120000_create_posts.rb"), env: CODEX)
    decision = JSON.parse(result.out).fetch("hookSpecificOutput")
    assert_equal "deny", decision["permissionDecision"]
    assert_includes decision["permissionDecisionReason"], "Do not write a migration file by hand"
    assert_equal "", hook("rails-generators", "guard.sh", stdin: patch_json("app/models/post.rb", "db/seeds.rb"), env: CODEX).out
  end

  def test_inject_context_reads_the_files_of_a_codex_patch
    install "rails-context", "audit_context"
    write "app/models/AGENTS.md", "# models rules\n"
    write "app/models/user.rb", "class User; end\n"
    commit
    out = hook("rails-context", "inject-context.sh", stdin: patch_json("app/models/user.rb"), env: CODEX).out
    assert_includes JSON.parse(out).dig("hookSpecificOutput", "additionalContext"), "# models rules"
  end

  def test_enforce_is_silent_outside_design_system_projects
    write "app/views/x/a.html.erb", %(<p class="bg-red-600">x</p>\n)
    commit
    assert_equal 0, hook("rails-design-system", "enforce.sh", "--hook", stdin: hook_json(path("app/views/x/a.html.erb"))).code
    assert_equal 0, hook("rails-design-system", "enforce.sh", "--hook", env: { "CLAUDE_PROJECT_DIR" => "" }).code
  end

  # -- the weekly maintenance notices ---------------------------------------

  def test_design_nudge_reports_each_reason_once_a_week
    design_app
    install "rails-design-system", "audit_design"
    commit "audit"
    git "remote", "add", "origin", "https://example.com/app.git"
    first = hook("rails-design-system", "maintenance-nudge.sh")
    message = system_message(first)
    assert_includes message, "bin/audit_design is not run in CI"
    refute_includes message, "differs"
    assert_equal "", hook("rails-design-system", "maintenance-nudge.sh").out, "at most once a week"
    assert_equal "", in_other_checkouts { |checkout| hook("rails-design-system", "maintenance-nudge.sh", env: { "CLAUDE_PROJECT_DIR" => checkout }).out },
                 "once a week for the repository, not for each worktree or clone"
  end

  # The output of the block for a git worktree of the test repo and for a clone
  # with the same origin, joined.
  def in_other_checkouts
    worktree = File.join(@data, "worktree")
    clone = File.join(@data, "clone")
    git "worktree", "add", "-q", worktree
    git "clone", "-q", @dir, clone
    Open3.capture3("git", "remote", "set-url", "origin", "https://example.com/app.git", chdir: clone)
    [worktree, clone].map { |checkout| yield File.realpath(checkout) }.join
  end

  def test_design_nudge_flags_outdated_scripts_leftover_hooks_and_findings
    design_app
    install "rails-design-system", "audit_design"
    append "bin/audit_design", "# local edit\n"
    write ".claude/settings.json", %({"hooks":{"PostToolUse":[{"hooks":[{"command":"bin/audit_design --hook"}]}]}}\n)
    write "config/ci.rb", %(step "Design: token audit", "bin/audit_design --strict"\n)
    append "app/views/x/a.html.erb", %(<p class="bg-gray-100">x</p>\n)
    message = system_message(hook("rails-design-system", "maintenance-nudge.sh"))
    assert_includes message, "bin/audit_design reports 1 finding(s)"
    assert_includes message, "differs from the installed skill version"
    assert_includes message, "old audit_design hooks in .claude/settings.json"
    refute_includes message, "not run in CI"
  end

  def test_design_nudge_is_silent_when_all_is_well_or_not_set_up
    assert_equal "", hook("rails-design-system", "maintenance-nudge.sh").out
    design_app
    install "rails-design-system", "audit_design"
    write "config/ci.rb", %(step "Design: token audit", "bin/audit_design --strict"\n)
    commit "ci"
    assert_equal "", hook("rails-design-system", "maintenance-nudge.sh").out
  end

  def test_context_nudge
    write "README", "x"
    commit
    assert_equal "", hook("rails-context", "maintenance-nudge.sh").out, "silent without bin/audit_context"

    install "rails-context", "audit_context"
    write "CLAUDE.md", "# root\n"
    write "app/models/CLAUDE.md", (1..200).map(&:to_s).join("\n") + "\n"
    File.symlink("CLAUDE.md", path("app/models/AGENTS.md"))
    6.times { |i| write "app/helpers/h#{i}.rb", "module H#{i}; end\n" }
    commit "context"
    git "remote", "add", "origin", "https://example.com/app.git"
    message = system_message(hook("rails-context", "maintenance-nudge.sh"))
    assert_includes message, "1 context file(s) over the size limit"
    assert_includes message, "1 director(ies) may need a context file"
    refute_includes message, "differs"
    assert_equal "", in_other_checkouts { |checkout| hook("rails-context", "maintenance-nudge.sh", env: { "CLAUDE_PROJECT_DIR" => checkout }).out },
                 "once a week for the repository, not for each worktree or clone"
  end

  # -- rails-context: the context reach log and report -----------------------

  def log_event(mode, session, extra = {})
    hook("rails-context", "log-context.sh", mode, stdin: JSON.generate({ "session_id" => session }.merge(extra)))
  end

  def report(*args)
    out, err, status = Open3.capture3(ruby_bin, File.join(REPO, "rails-context/skills/rails-context/scripts/context_report"), *args, chdir: path("app"))
    Result.new(out, err, status)
  end

  def context_app
    install "rails-context", "audit_context"
    write "CLAUDE.md", "# root\n"
    write "app/models/CLAUDE.md", "# models\n"
    write "app/services/CLAUDE.md", "# services\n"
    write "app/helpers/CLAUDE.md", "# helpers\n"
    write "app/models/user.rb", "class User; end\n"
    write "app/services/pay.rb", "class Pay; end\n"
    commit "init"
  end

  def test_context_log_is_silent_without_rails_context
    write "README", "x"
    commit
    log_event("start", "s1")
    refute File.exist?(path(".git/claude-context-log.jsonl"))
  end

  def test_context_report_measures_reach_and_the_coverage_gap
    context_app
    assert_includes report.out, "No context log yet"

    # Session 1 changes models (reached by a nested load) and services (never reached).
    log_event("start", "s1")
    log_event("load", "s1", "file_path" => path("CLAUDE.md"), "load_reason" => "session_start")
    log_event("load", "s1", "file_path" => path("app/models/CLAUDE.md"), "load_reason" => "nested_traversal",
                            "trigger_file_path" => path("app/models/user.rb"))
    append "app/models/user.rb", "# edit\n"          # an edit by any tool, e.g. sed -i
    write "app/services/refund.rb", "class Refund; end\n" # an untracked new file
    log_event("stop", "s1")
    log_event("stop", "s1") # an unchanged turn writes nothing new
    commit "work"

    # Session 2 reads the services file on purpose (via its AGENTS.md symlink path), then changes it.
    log_event("start", "s2")
    log_event("read", "s2", "tool_input" => { "file_path" => path("app/services/AGENTS.md") })
    log_event("read", "s2", "tool_input" => { "file_path" => path("app/services/pay.rb") }) # not a context file
    append "app/services/pay.rb", "# edit\n"
    log_event("stop", "s2")

    lines = File.readlines(path(".git/claude-context-log.jsonl"))
    assert_equal 1, lines.count { |line| line.include?('"s":"s1","e":"changed"') }, "unchanged turns are not logged twice"
    assert_equal 1, lines.count { |line| line.include?('"e":"read"') }

    out = report.out
    assert_includes out, "Context reach - 2 session(s)"
    assert_match(%r{app/services/CLAUDE.md\s+2\s+1\s+1\s+read 1}, out)
    assert_match(%r{app/models/CLAUDE.md\s+1\s+1\s+0\s+nested 1}, out)
    assert_includes out, "Never reached Claude: app/helpers/CLAUDE.md"
    assert_includes out, "Root CLAUDE.md: 1 KB, loaded in 1 of 2 session(s)."
    assert_includes out, "Gap = sessions that changed code"
    assert_includes report("--days", "0").out, "No sessions logged"
  end

  # -- rails-context: directory context for code touched without Read ----------

  def tool_call(tool, tool_input, session: "s1", cwd: @dir)
    hook("rails-context", "inject-context.sh",
         stdin: JSON.generate("session_id" => session, "cwd" => cwd, "tool_name" => tool, "tool_input" => tool_input))
  end

  def injected(result)
    result.out.empty? ? nil : JSON.parse(result.out).dig("hookSpecificOutput", "additionalContext")
  end

  def test_inject_context_is_silent_without_rails_context
    write "app/models/CLAUDE.md", "# models\n"
    write "app/models/user.rb", "class User; end\n"
    commit
    result = tool_call("Bash", { "command" => "cat app/models/user.rb" })
    assert_equal 0, result.code
    assert_equal "", result.out
  end

  def test_inject_context_hands_over_the_chain_once_per_session
    context_app
    write "app/CLAUDE.md", "# app\n"
    write "app/models/concerns/CLAUDE.md", "# concerns\n"

    context = injected(tool_call("Bash", { "command" => %(sed -i '' 's/User/Person/' "app/models/user.rb" && echo done) }))
    assert_includes context, "Contents of #{@dir}/app/CLAUDE.md:\n\n# app"
    assert_includes context, "Contents of #{@dir}/app/models/CLAUDE.md:\n\n# models"
    refute_includes context, "# root", "the root file loads at session start"
    refute_includes context, "# concerns", "only ancestors of the touched path"
    assert_operator context.index("# app"), :<, context.index("# models"), "outermost first"

    assert_nil injected(tool_call("Bash", { "command" => "grep -n User app/models/user.rb:1" })), "once per session"
    refute_nil injected(tool_call("Bash", { "command" => "cat app/models/user.rb" }, session: "s2")), "a new session gets it again"

    log_event("compact", "s1")
    refute_nil injected(tool_call("Bash", { "command" => "cat app/models/user.rb" })), "and again after a compaction"
  end

  # The current layout: AGENTS.md holds the context and CLAUDE.md imports it. The
  # hook hands over what Claude Code would load - the import expanded, plus any
  # Claude-only lines - never the one-line stub; the report names the AGENTS.md.
  def test_inject_context_and_report_follow_the_agents_md_import
    install "rails-context", "audit_context"
    write "AGENTS.md", "# root\n"
    write "CLAUDE.md", "@AGENTS.md\n"
    write "app/models/AGENTS.md", "# models\nshared rule\n"
    write "app/models/CLAUDE.md", "@AGENTS.md\n\nClaude-only rule\n"
    write "app/services/AGENTS.md", "# services\n"
    write "app/models/user.rb", "class User; end\n"
    write "app/services/pay.rb", "class Pay; end\n"
    commit "init"
    log_event("start", "s1")
    context = injected(tool_call("Bash", { "command" => "sed -i '' 's/User/Person/' app/models/user.rb" }))
    assert_includes context, "Contents of #{@dir}/app/models/AGENTS.md:\n\n# models\nshared rule\n\nClaude-only rule"
    refute_includes context, "@AGENTS.md"
    assert_includes injected(tool_call("Edit", { "file_path" => path("app/services/pay.rb") })),
                    "Contents of #{@dir}/app/services/AGENTS.md:\n\n# services", "an AGENTS.md without its CLAUDE.md yet"
    append "app/models/user.rb", "# edit\n"
    log_event("stop", "s1")
    out = report.out
    assert_match(%r{^app/models/AGENTS.md\s+1\s+1\s+0\s+hook 1}, out)
    assert_includes out, "Root AGENTS.md: 1 KB"
  end

  # Claude Code replaces a hook string over 10,000 characters with a 2,000-character
  # preview, and Codex does so at about 2,500 tokens.
  def big_context(title, bytes)
    lines = ["# #{title}\n"]
    lines << "- #{title} rule #{lines.size}: ünïcode and text to fill the line of this rule\n" while lines.join.bytesize < bytes
    lines.join
  end

  def hand_overs(count, session: "s1", agent: nil)
    Array.new(count) do
      input = { "session_id" => session, "cwd" => @dir, "tool_name" => "Bash", "tool_input" => { "command" => "cat app/models/user.rb" } }
      input["agent_id"] = agent if agent
      injected(hook("rails-context", "inject-context.sh", stdin: JSON.generate(input)))
    end
  end

  def test_inject_context_splits_what_does_not_fit_in_one_message
    context_app
    app = big_context("app", 6_000)
    models = big_context("models", 21_000)
    write "app/CLAUDE.md", app
    write "app/models/CLAUDE.md", models
    given = hand_overs(5)
    assert_nil given.last, "nothing is left"
    given.compact!
    given.each { |text| assert_operator text.bytesize, :<=, 9_500 }
    assert_includes given.first, "# models", "the nearest file comes first"
    assert_includes given.first, "- #{@dir}/app/models/CLAUDE.md, from line "
    assert_includes given.first, "- #{@dir}/app/CLAUDE.md\n"
    refute_includes given.last, "read the rest"
    (app.lines + models.lines).each { |line| assert_equal 1, given.join("\n").scan(line.chomp).size, line }
    refute_nil hand_overs(1, session: "s2").first, "a new session starts from the top"
    log_event("compact", "s1")
    assert_includes hand_overs(1).first, "# models", "and so does a compacted one"
  end

  def test_inject_context_stops_when_claude_reads_the_rest_itself
    context_app
    write "app/models/CLAUDE.md", big_context("models", 21_000)
    log_event("start", "s1")
    refute_nil hand_overs(1).first
    append "app/models/user.rb", "# edit\n"
    log_event("stop", "s1")
    assert_match(%r{app/models/CLAUDE.md\s+1\s+0\s+1\s}, report.out, "a part is not the whole file")
    log_event("read", "s1", "tool_input" => { "file_path" => path("app/models/CLAUDE.md") })
    assert_nil hand_overs(1).first
  end

  def test_inject_context_survives_one_very_long_line
    context_app
    write "app/models/CLAUDE.md", "# models\n#{'ü' * 12_000}\n- last rule\n"
    given = hand_overs(4).compact
    given.each { |text| assert_operator text.bytesize, :<=, 9_500 }
    assert_includes given.join, "- last rule"
    assert_includes given.join, "[line cut"
  end

  def test_inject_context_treats_each_subagent_as_its_own_context
    context_app
    log_event("load", "s1", "file_path" => path("app/models/CLAUDE.md"), "load_reason" => "nested_traversal")
    assert_nil hand_overs(1).first, "the main session has it"
    assert_includes hand_overs(1, agent: "a1").first, "# models", "its subagent does not"
    assert_nil hand_overs(1, agent: "a1").first, "once per subagent"
    log_event("load", "s1", "file_path" => path("app/models/CLAUDE.md"), "load_reason" => "nested_traversal", "agent_id" => "a2")
    assert_nil hand_overs(1, agent: "a2").first, "loaded in the subagent itself"
    log_event("compact", "s1")
    assert_nil hand_overs(1, agent: "a1").first, "compacting the main session leaves the subagent's context alone"
  end

  def test_inject_context_gives_parallel_calls_different_parts
    context_app
    write "app/models/CLAUDE.md", big_context("models", 21_000)
    given = Array.new(3) { Thread.new { hand_overs(1).first } }.map(&:value)
    assert_equal 3, given.compact.uniq.size
  end

  def test_inject_context_skips_files_that_already_reached_claude
    context_app
    log_event("start", "s1")
    log_event("load", "s1", "file_path" => path("app/models/CLAUDE.md"), "load_reason" => "nested_traversal")
    assert_nil injected(tool_call("Edit", { "file_path" => path("app/models/user.rb") }))

    # A context file read through the shell is logged as read, not handed over again.
    assert_nil injected(tool_call("Bash", { "command" => "cat app/services/AGENTS.md" }))
    assert_nil injected(tool_call("Bash", { "command" => "cat app/services/pay.rb" }))
    assert_includes File.read(path(".git/claude-context-log.jsonl")), %("s":"s1","e":"read","f":"app/services/CLAUDE.md")
  end

  def test_inject_context_finds_paths_from_every_tool
    context_app
    assert_includes injected(tool_call("Write", { "file_path" => path("app/services/refund.rb") }, session: "w")), "# services"
    assert_includes injected(tool_call("Grep", { "path" => "app/helpers" }, session: "g")), "# helpers"
    assert_includes injected(tool_call("Bash", { "command" => "cat > app/services/new.rb <<'RUBY'\nclass New; end\nRUBY" }, session: "h")),
                    "# services", "a new file in an existing directory"
    assert_includes injected(tool_call("Bash", { "command" => "cat user.rb" }, session: "c", cwd: path("app/models"))),
                    "# models", "paths relative to the shell's directory"
    assert_includes injected(tool_call("Bash", { "command" => "rg --glob=app/models/*.rb User" }, session: "f")), "# models"

    assert_nil injected(tool_call("Bash", { "command" => "echo hello world && git status" }, session: "n"))
    assert_nil injected(tool_call("Bash", { "command" => "cat README CLAUDE.md /etc/hosts" }, session: "n"))
    assert_nil injected(tool_call("Bash", { "command" => "cat user.rb" }, session: "n", cwd: path("app/services"))),
               "a missing file without a slash is just a word"
  end

  # A Rails app inside a larger repository (rihlo/studio, runner/hub), with the
  # session opened at the repository top.
  def test_context_hooks_report_and_audit_work_for_an_app_below_the_project
    write "CLAUDE.md", "# repo\n"
    install "rails-context", "audit_context", "web/"
    write "web/CLAUDE.md", "# web root\n"
    write "web/app/models/CLAUDE.md", "# models\n"
    File.symlink("CLAUDE.md", path("web/app/models/AGENTS.md"))
    write "web/app/models/user.rb", "class User; end\n"
    commit "init"

    log_event("start", "s1")
    context = injected(tool_call("Bash", { "command" => "sed -i '' 's/User/Person/' web/app/models/user.rb" }))
    assert_includes context, "Contents of #{@dir}/web/CLAUDE.md:\n\n# web root", "an app's root file does not load at session start"
    assert_includes context, "Contents of #{@dir}/web/app/models/CLAUDE.md:\n\n# models"
    refute_includes context, "# repo"
    append "web/app/models/user.rb", "# edit\n" # a tracked file, changed
    log_event("stop", "s1")
    log = File.read(path(".git/claude-context-log.jsonl"))
    assert_includes log, %("e":"inject","f":"web/app/models/CLAUDE.md")
    assert_includes log, %("e":"changed","files":["web/app/models/user.rb"])

    # A session opened inside the app logs the same repository-relative paths.
    hook("rails-context", "log-context.sh", "load", stdin: JSON.generate("session_id" => "s2", "file_path" => path("web/app/models/CLAUDE.md")),
                                                    env: { "CLAUDE_PROJECT_DIR" => path("web") })
    assert_includes File.read(path(".git/claude-context-log.jsonl")), %("s":"s2","e":"load","f":"web/app/models/CLAUDE.md")

    out, = Open3.capture3(ruby_bin, File.join(REPO, "rails-context/skills/rails-context/scripts/context_report"), chdir: path("web/app"))
    assert_includes out, "Context reach in web/ - 2 session(s)"
    assert_match(%r{^app/models/CLAUDE.md\s+1\s+2\s+0\s}, out)

    commit "work"
    audit, = Open3.capture3(ruby_bin, path("web/bin/audit_context"), chdir: @dir)
    assert_includes audit, "== app/models/CLAUDE.md"
    assert_includes audit, "     - app/models/user.rb"
    refute_includes audit, "web/app/models/user.rb"

    6.times { |i| write "web/app/helpers/h#{i}.rb", "module H#{i}; end\n" }
    commit "helpers"
    assert_includes system_message(hook("rails-context", "maintenance-nudge.sh")), "web/: 1 director(ies) may need a context file"
  end

  def test_context_report_counts_only_the_changes_a_session_touched
    context_app
    log_event("start", "s1")
    tool_call("Bash", { "command" => "sed -i '' 's/User/Person/' app/models/user.rb" })
    append "app/models/user.rb", "# edit\n"
    append "app/services/pay.rb", "# another session's uncommitted work\n"
    log_event("stop", "s1")
    out = report.out
    assert_match(%r{app/models/CLAUDE.md\s+1\s+1\s+0\s}, out)
    assert_match(%r{app/services/CLAUDE.md\s+0\s+0\s+0\s}, out, "not this session's change")
    tool_call("Bash", { "command" => "cat app/models/user.rb" })
    assert_equal 1, File.read(path(".git/claude-context-log.jsonl")).scan(%("e":"touch")).size, "a path is logged once per session"
  end

  def test_context_report_counts_hook_hand_overs_as_reach
    context_app
    log_event("start", "s1")
    tool_call("Bash", { "command" => "sed -i '' 's/Pay/Payment/' app/services/pay.rb" })
    append "app/services/pay.rb", "# edit\n"
    log_event("stop", "s1")
    assert_match(%r{app/services/CLAUDE.md\s+1\s+1\s+0\s+hook 1}, report.out)
  end

  # -- capture: the correction hint ------------------------------------------

  def prompt_hint(prompt)
    out = hook("capture", "correction-hint.sh", stdin: JSON.generate("session_id" => "s", "prompt" => prompt)).out
    out.empty? ? nil : JSON.parse(out).dig("hookSpecificOutput", "additionalContext")
  end

  CORRECTIONS = [
    "no, don't use trailing slashes",
    "Don't add icons to buttons",
    "never commit to main",
    "I already told you to use Phlex",
    "from now on run the tests before committing",
    "why did you change the header again?",
    "you keep adding a dot to the status badge",
    "update CLAUDE.md so you stop doing this",
    "stop using inline styles",
    "no, never push without asking",
    "We don't want any licensed fonts, use free versions only",
    "we should always redirect /subscribe/{code} to /subscribe/{code}?afmc={code}"
  ].freeze

  NOT_CORRECTIONS = [
    "add a pagination component to the bids page",
    "Make the button blue",
    "what does this method do?",
    "/rails-context:rails-context",
    "<command-name>/capture:capture</command-name>",
    "<task-notification>\n<task-id>a8</task-id>\n<status>completed</status>\n<note>A task-notification fires each time this agent stops.</note>\n</task-notification>",
    "<local-command-stdout>you keep adding</local-command-stdout>",
    "nothing else, thanks",
    "no thats fine",
    "nope, leave it",
    "dont deploy yet",
    "don't merge it yet, I want to check",
    "stop the server"
  ].freeze

  def test_correction_hint_fires_on_corrections_and_rules
    CORRECTIONS.each { |prompt| assert_includes prompt_hint(prompt).to_s, "capture skill", prompt }
  end

  def test_correction_hint_stays_quiet_otherwise
    NOT_CORRECTIONS.each { |prompt| assert_nil prompt_hint(prompt), prompt }
    unattended = hook("capture", "correction-hint.sh", stdin: JSON.generate("prompt" => "never commit to main"), env: { "CLAUDE_CODE_SESSION_ATTENDED" => "0" })
    assert_equal "", unattended.out, "no one to offer to in a headless or SDK run"
    assert_equal "", hook("capture", "correction-hint.sh", stdin: "not json").out
  end

  # -- the delegation notes -------------------------------------------------

  def test_design_reviewer_note_only_in_design_system_apps
    assert_equal "", hook("rails-design-system", "reviewer-context.sh").out
    design_app
    context = JSON.parse(hook("rails-design-system", "reviewer-context.sh").out).dig("hookSpecificOutput", "additionalContext")
    assert_includes context, "rails-design-system:design-reviewer"
    assert_includes context, "in the same message"
  end

  def test_specialists_note_only_in_rails_apps_including_one_level_down
    assert_equal "", hook("rails-specialists", "delegation-context.sh").out
    write "api/config/application.rb", "module Api\n  class Application < Rails::Application\n  end\nend\n"
    context = JSON.parse(hook("rails-specialists", "delegation-context.sh").out).dig("hookSpecificOutput", "additionalContext")
    assert_includes context, "rails-specialists:rails-reviewer"
    assert_includes context, "in one message so they run in parallel"
    assert_includes context, "a subagent that follows the skill of that name"
    %w[rails-tester rails-debugger rails-model].each { |gone| refute_includes context, gone }
  end

  def test_minitest_note_only_in_rails_apps_tested_with_minitest
    write "config/application.rb", "class App < Rails::Application\nend\n"
    assert_equal "", hook("rails-minitest", "session-context.sh").out, "no test/test_helper.rb"
    write "test/test_helper.rb", "require \"rails/test_help\"\n"
    write "Gemfile", "gem \"rails\"\ngem \"rspec-rails\"\n"
    assert_equal "", hook("rails-minitest", "session-context.sh").out, "an RSpec app"
    write "Gemfile", "gem \"rails\"\n"
    context = JSON.parse(hook("rails-minitest", "session-context.sh").out).dig("hookSpecificOutput", "additionalContext")
    assert_includes context, "load the rails-minitest:rails-minitest skill"
    refute_includes context, "minitest-runner"
    assert_includes context, "more than one test file, use toolsmith-check-run when it is on PATH"
    assert_includes context, "Run a single test file directly"
    assert_includes context, "Skip the run when only docs"
  end

  def test_view_component_note_only_in_rails_apps_that_use_view_component
    write "config/application.rb", "class App < Rails::Application\nend\n"
    write "Gemfile.lock", "GEM\n  specs:\n    rails (8.1.4)\n"
    assert_equal "", hook("rails-view-component", "session-context.sh").out, "no view_component"
    write "Gemfile.lock", "GEM\n  specs:\n    rails (8.1.4)\n    view_component (4.15.0)\n"
    context = JSON.parse(hook("rails-view-component", "session-context.sh").out).dig("hookSpecificOutput", "additionalContext")
    assert_includes context, "load the rails-view-component:rails-view-component skill"
    assert_includes context, "Turbo Streams or frames"
    refute_includes context, "component-builder"
  end

  def test_view_component_note_finds_an_app_one_level_down_from_its_gemfile
    write "web/config/application.rb", "module Web\n  class Application < Rails::Application\n  end\nend\n"
    write "web/Gemfile", "gem 'rails'\ngem \"view_component\", \"~> 4.15\"\n"
    assert_equal "SessionStart", JSON.parse(hook("rails-view-component", "session-context.sh").out).dig("hookSpecificOutput", "hookEventName")
  end

  def test_hotwire_note_only_in_rails_apps_that_use_hotwire
    write "config/application.rb", "class App < Rails::Application\nend\n"
    write "Gemfile.lock", "GEM\n  specs:\n    rails (8.1.4)\n"
    assert_equal "", hook("rails-hotwire", "session-context.sh").out, "no turbo-rails or stimulus-rails"
    write "Gemfile.lock", "GEM\n  specs:\n    rails (8.1.4)\n    stimulus-rails (1.3.4)\n"
    context = JSON.parse(hook("rails-hotwire", "session-context.sh").out).dig("hookSpecificOutput", "additionalContext")
    assert_includes context, "load the rails-hotwire:rails-hotwire skill"
    assert_includes context, "does nothing or misbehaves"
    refute_includes context, "hotwire-builder"
  end

  def test_hotwire_note_finds_an_app_one_level_down_from_its_gemfile
    write "web/config/application.rb", "module Web\n  class Application < Rails::Application\n  end\nend\n"
    write "web/Gemfile", "gem 'rails'\ngem \"turbo-rails\"\n"
    assert_equal "SessionStart", JSON.parse(hook("rails-hotwire", "session-context.sh").out).dig("hookSpecificOutput", "hookEventName")
  end

  def test_minitest_note_finds_an_app_one_level_down
    write "web/config/application.rb", "module Web\n  class Application < Rails::Application\n  end\nend\n"
    write "web/test/test_helper.rb", "\n"
    assert_equal "SessionStart", JSON.parse(hook("rails-minitest", "session-context.sh").out).dig("hookSpecificOutput", "hookEventName")
  end

  # -- the first-touch notes ------------------------------------------------

  # Each call works in the app at web/; file paths are relative to the cwd.
  FIRST_TOUCH = {
    "rails-view-component" => ["Write", { "file_path" => "web/app/components/card_component.rb" }],
    "rails-hotwire" => ["Bash", { "command" => "cat > web/app/javascript/controllers/tabs_controller.js <<'JS'\nJS" }],
    "rails-minitest" => ["Edit", { "file_path" => "web/test/models/user_test.rb" }],
    "rails-generators" => ["Bash", { "command" => "cd web && bin/rails generate migration AddSlugToPosts slug:string" }]
  }.freeze

  def test_first_touch_notes_once_per_session_and_never_in_subagents
    FIRST_TOUCH.each do |plugin, (tool, tool_input)|
      assert_equal "", hook(plugin, "first-touch.sh", stdin: JSON.generate("session_id" => "#{plugin}-none", "tool_name" => tool, "tool_input" => tool_input)).out,
                   "#{plugin}: silent outside a Rails app"
    end
    rails_config "web/"
    FIRST_TOUCH.each do |plugin, (tool, tool_input)|
      hook(plugin, "session-context.sh") # a new session searches for the apps again
      outside = tool_input.transform_values { |text| text.gsub("web", "lib") }
      assert_equal "", hook(plugin, "first-touch.sh", stdin: JSON.generate("session_id" => "#{plugin}-out", "tool_name" => tool, "tool_input" => outside)).out,
                   "#{plugin}: silent for a path outside every Rails app"
      note = lambda do |session, extra = {}|
        # Each plugin has its own data directory in Claude Code; here they share one.
        out = hook(plugin, "first-touch.sh", stdin: JSON.generate({ "session_id" => "#{plugin}-#{session}", "tool_name" => tool, "tool_input" => tool_input }.merge(extra))).out
        out.empty? ? nil : JSON.parse(out).dig("hookSpecificOutput", "additionalContext")
      end
      assert_includes note.call("s1").to_s, "#{plugin}:#{plugin}", plugin
      assert_nil note.call("s1"), "#{plugin}: once per session"
      refute_nil note.call("s2"), "#{plugin}: a new session"
      assert_nil note.call("s3", "agent_id" => "a1"), "#{plugin}: not in a subagent"
      other = hook(plugin, "first-touch.sh", stdin: JSON.generate("session_id" => "s4", "tool_name" => "Bash", "tool_input" => { "command" => "git status" }))
      assert_equal ["", 0], [other.out, other.code], "#{plugin}: other work"
    end
  end

  # -- rails-generators -------------------------------------------------------

  def test_generators_note_only_in_rails_apps_including_one_level_down
    assert_equal "", hook("rails-generators", "session-context.sh").out
    write "web/config/application.rb", "module Web\n  class Application < Rails::Application\n  end\nend\n"
    context = JSON.parse(hook("rails-generators", "session-context.sh").out).dig("hookSpecificOutput", "additionalContext")
    assert_includes context, "`bin/rails generate migration`"
    assert_includes context, "never hand-pick a migration timestamp"
    assert_includes context, "Load the rails-generators:rails-generators skill"
  end

  def rails_app(prefix = "")
    write "#{prefix}bin/rails", "#!/usr/bin/env ruby\n"
    write "#{prefix}config/application.rb", "class App < Rails::Application\nend\n"
    write "#{prefix}db/schema.rb", "ActiveRecord::Schema[8.1].define(version: 2026_09_30_160000) do\nend\n"
    write "#{prefix}db/migrate/20260930160000_add_name_to_users.rb", "class AddNameToUsers < ActiveRecord::Migration[8.1]\nend\n"
  end

  def guard(tool, tool_input)
    stdin = JSON.generate("tool_name" => tool, "cwd" => @dir, "tool_input" => tool_input)
    out = hook("rails-generators", "guard.sh", stdin: stdin).out
    out.empty? ? {} : JSON.parse(out).fetch("hookSpecificOutput")
  end

  def refused(tool, tool_input)
    decision = guard(tool, tool_input)
    decision["permissionDecision"] == "deny" ? decision["permissionDecisionReason"] : nil
  end

  def test_guard_refuses_a_hand_written_migration_and_allows_editing_a_generated_one
    rails_app
    reason = refused("Write", "file_path" => path("db/migrate/20261009120000_create_posts.rb"))
    assert_includes reason, "`bin/rails generate migration AddPublishedAtToPosts published_at:datetime:index`"
    assert_includes refused("Write", "file_path" => path("db/queue_migrate/20261009120000_x.rb")), "published_at:datetime:index --database queue`"
    write "db/migrate/20261009120001_create_posts.rb", "class CreatePosts < ActiveRecord::Migration[8.1]\nend\n"
    assert_equal({}, guard("Write", "file_path" => path("db/migrate/20261009120001_create_posts.rb")), "generated and not yet run")
  end

  def test_guard_notes_an_edit_to_a_migration_that_has_already_run
    rails_app
    ["perl -0pi -e 's/end/x/' db/migrate/*_add_name_to_users.rb", "sed -i '' 's/a/b/' db/migrate/20260930160000_add_name_to_users.rb"].each do |command|
      shell = guard("Bash", "command" => command)
      assert_nil shell["permissionDecision"], command
      assert_includes shell["additionalContext"].to_s, "`bin/rails db:migrate:down VERSION=20260930160000`", command
    end
    assert_equal({}, guard("Bash", "command" => "cat db/migrate/*_add_name_to_users.rb"), "a read")
    decision = guard("Edit", "file_path" => path("db/migrate/20260930160000_add_name_to_users.rb"))
    assert_nil decision["permissionDecision"]
    assert_includes decision["additionalContext"], "`bin/rails db:migrate:down VERSION=20260930160000`"
    FileUtils.rm(path("db/schema.rb"))
    write "db/structure.sql", "INSERT INTO \"schema_migrations\" (version) VALUES\n('20260930160000');\n"
    assert_includes guard("Edit", "file_path" => path("db/migrate/20260930160000_add_name_to_users.rb"))["additionalContext"], "has already run"
    write "db/structure.sql", "\n"
    assert_equal({}, guard("Edit", "file_path" => path("db/migrate/20260930160000_add_name_to_users.rb")))
  end

  def test_guard_refuses_edits_to_schema_dumps_credentials_and_the_lockfile
    rails_app
    assert_includes refused("Edit", "file_path" => path("db/schema.rb")), "`git checkout <base> -- db/schema.rb`"
    assert_includes refused("Write", "file_path" => path("db/queue_schema.rb")), "queue_schema.rb is generated"
    assert_includes refused("Edit", "file_path" => path("db/structure.sql")), "structure.sql is generated"
    assert_includes refused("Write", "file_path" => path("config/credentials/production.yml.enc")), "`bin/rails credentials:edit`"
    assert_includes refused("Edit", "file_path" => path("Gemfile.lock")), "`bundle update NAME --conservative`"
    assert_equal({}, guard("Edit", "file_path" => path("db/seeds.rb")))
    assert_equal({}, guard("Edit", "file_path" => path("Gemfile")))
  end

  def test_guard_refuses_shell_writes_and_allows_shell_reads
    rails_app
    {
      "cat > db/migrate/20261009120000_create_posts.rb <<'EOF'\nclass CreatePosts\nEOF" => "Do not write a migration file by hand",
      "sed -i '' 's/a/b/' db/schema.rb" => "schema.rb is generated",
      "bundle exec rails runner 1 && echo x | tee -a Gemfile.lock" => "Bundler writes Gemfile.lock",
      "toolsmith-text-replace <<'EOF'\n@@ db/schema.rb\n-a\n+b\nEOF" => "schema.rb is generated",
      "cp ../other/db/migrate/20250101000000_x.rb db/migrate/20261009120000_x.rb" => "Do not write a migration file by hand"
    }.each do |command, message|
      assert_includes refused("Bash", "command" => command).to_s, message, command
    end
    [
      "cat db/schema.rb | head",
      "git checkout main -- db/schema.rb && bin/rails db:migrate",
      "bin/rails generate migration AddTitleToPosts title:string > /dev/null",
      "cat > db/migrate/20260930160000_add_name_to_users.rb <<'EOF'\nclass AddNameToUsers\nEOF",
      "ls db/migrate"
    ].each { |command| assert_nil refused("Bash", "command" => command), command }
  end

  # Only the files a toolsmith spec names in its headers are written; heredoc
  # content and the command's other parts are not.
  def test_guard_reads_toolsmith_targets_from_spec_headers_only
    rails_app
    {
      "toolsmith-files-write <<'EOF'\n=== db/migrate/20261009120000_create_posts.rb\nclass CreatePosts\nEOF" => "Do not write a migration file by hand",
      "toolsmith-files-write --marker '###' <<'EOF'\n### config/master.yml.enc\nx\nEOF" => "`bin/rails credentials:edit`",
      "cd . && toolsmith-text-replace <<EOF\n@@ app/a.rb\n-a\n+b\n@@ Gemfile.lock --all\n-a\n+b\nEOF" => "Bundler writes Gemfile.lock",
      "grep -c x <<< EOF\necho $((1<<2))\necho x > db/schema.rb\nEOF" => "schema.rb is generated"
    }.each do |command, message|
      assert_includes refused("Bash", "command" => command).to_s, message, command
    end
    [
      "grep -n ' view_component (' Gemfile.lock; toolsmith-text-replace <<'EOF'\n@@ app/a.rb\n-a\n+b\nEOF",
      "toolsmith-text-replace <<'EOF'\n@@ app/a.rb\n-a\n+b\nEOF\nbin/rails db:migrate && git diff --stat db/schema.rb",
      "toolsmith-text-replace <<'EOF'\n@@ config/environments/production.rb\n-a\n+# The master key unlocks config/credentials.yml.enc on the server\nEOF",
      "toolsmith-files-write <<'EOF'\n=== docs/notes.md\nNever run `echo x > db/schema.rb` or edit Gemfile.lock.\nEOF",
      "cat > docs/notes.md <<-EOF\n\techo x > db/schema.rb\n\tEOF\nls"
    ].each { |command| assert_nil refused("Bash", "command" => command), command }
  end

  def test_guard_finds_an_app_below_the_project_and_is_silent_outside_rails
    write "db/migrate/20261009120000_x.rb.keep", ""
    assert_equal({}, guard("Write", "file_path" => path("db/migrate/20261009120000_create_posts.rb")), "no Rails app")
    assert_equal({}, guard("Edit", "file_path" => path("Gemfile.lock")))
    rails_app("api/")
    guard("Write", "file_path" => path("api/config/application.rb")) # the call that made the app drops the list
    reason = refused("Bash", "command" => "echo x > api/db/migrate/20261009120000_create_posts.rb")
    assert_includes reason, "(run it in #{path('api')})"
    assert_equal "", hook("rails-generators", "guard.sh", stdin: JSON.generate("tool_name" => "Read", "tool_input" => { "file_path" => path("app/models/user.rb") })).out
  end
end
