# frozen_string_literal: true

require_relative "test_helper"

# The marketplace's own structure rules from AGENTS.md, checked so a broken
# manifest, a missing README row, or a hook pointing at a missing script fails CI
# instead of failing for users after an update.
class RepoTest < Minitest::Test
  def marketplace
    JSON.parse(File.read(File.join(REPO, ".claude-plugin/marketplace.json")))
  end

  def plugin_dirs
    Dir.glob(File.join(REPO, "*/.claude-plugin/plugin.json")).map { |file| File.basename(File.dirname(File.dirname(file))) }.sort
  end

  def frontmatter(file)
    File.read(file)[/\A---\n(.*?)\n---\n/m, 1].to_s
  end

  def test_marketplace_lists_every_plugin_and_names_match
    entries = marketplace.fetch("plugins")
    assert_equal plugin_dirs, entries.map { |entry| entry["name"] }.sort
    entries.each do |entry|
      assert_equal "./#{entry['name']}", entry["source"]
      manifest = JSON.parse(File.read(File.join(REPO, entry["name"], ".claude-plugin/plugin.json")))
      assert_equal entry["name"], manifest["name"]
      assert_match(/\A\d+\.\d+\.\d+\z/, manifest["version"], "#{entry['name']} needs a semver version")
    end
  end

  def test_root_readme_has_a_row_per_plugin
    readme = File.read(File.join(REPO, "README.md"))
    plugin_dirs.each { |name| assert_includes readme, "[`#{name}`](#{name}/)" }
  end

  def skill_files
    Dir.glob(File.join(REPO, "*/skills/*/SKILL.md"))
  end

  # Codex and OpenCode find a skill only at <plugin>/skills/<name>/SKILL.md, and
  # Claude Code finds it there too.
  def test_every_plugin_keeps_its_skills_where_every_agent_finds_them
    assert_empty Dir.glob(File.join(REPO, "*/SKILL.md")), "a skill belongs in <plugin>/skills/<name>/"
    plugin_dirs.each { |name| refute_empty Dir.glob(File.join(REPO, name, "skills/*/SKILL.md")), "#{name} ships no skill" }
  end

  def test_skill_and_agent_names_match_their_files
    skill_files.each { |skill| assert_includes frontmatter(skill), "name: #{File.basename(File.dirname(skill))}\n" }
    assert_equal skill_files.size, skill_files.map { |skill| File.basename(File.dirname(skill)) }.uniq.size, "skill names are global in OpenCode"
  end

  # An agent is a thin Claude Code wrapper: it preloads the skill of the same name,
  # which holds the instructions, so other coding agents can follow them too.
  def test_every_agent_wraps_the_skill_of_its_name
    Dir.glob(File.join(REPO, "*/agents/*.md")).each do |agent|
      plugin = File.basename(File.dirname(File.dirname(agent)))
      name = File.basename(agent, ".md")
      meta = YAML.safe_load(frontmatter(agent))
      assert_equal name, meta["name"]
      assert_equal ["#{plugin}:#{name}"], meta["skills"], agent
      assert File.exist?(File.join(REPO, plugin, "skills", name, "SKILL.md")), "#{agent} has no skill"
    end
  end

  # Skill text uses only the open Agent Skills format: the six frontmatter fields
  # of the specification, and no variable that only Claude Code expands.
  def test_skills_use_only_what_every_agent_supports
    skill_files.each do |file|
      extra = YAML.safe_load(frontmatter(file)).keys - %w[name description license compatibility metadata allowed-tools]
      assert_empty extra, file
      refute_includes File.read(file), "${CLAUDE_", file
    end
  end

  # Claude Code parses the frontmatter as YAML; a plain value with ": " in it is
  # invalid YAML even when the listing happens to show it.
  def test_skill_and_agent_frontmatter_is_valid_yaml
    (skill_files + Dir.glob(File.join(REPO, "*/agents/*.md"))).each do |file|
      meta = YAML.safe_load(frontmatter(file))
      assert_kind_of String, meta["name"], file
      assert_kind_of String, meta["description"], file
    rescue Psych::SyntaxError => e
      flunk "#{file}: #{e.message}"
    end
  end

  # When the skill listing is over budget, Claude Code drops descriptions from
  # the least-used skills first, and a skill listed with no description is rarely
  # invoked. Short descriptions keep the whole listing inside the budget.
  def test_skill_descriptions_stay_short
    skill_files.each do |file|
      size = YAML.safe_load(frontmatter(file))["description"].size
      assert_operator size, :<=, 500, "#{file}: description is #{size} characters; keep it to 500 with the trigger first"
    end
  end

  def test_hooks_parse_and_point_at_scripts_that_exist
    Dir.glob(File.join(REPO, "*/hooks/hooks.json")).each do |file|
      plugin_root = File.dirname(File.dirname(file))
      # Codex rejects a hooks file with any other top-level key.
      assert_equal ["hooks"], JSON.parse(File.read(file)).keys, file
      commands = JSON.parse(File.read(file)).fetch("hooks").values.flatten.flat_map { |group| group.fetch("hooks") }.map { |hook| hook.fetch("command") }
      refute_empty commands
      commands.each do |command|
        command.scan(%r{\$\{CLAUDE_PLUGIN_ROOT\}/([^"\s]+)}).flatten.each do |rel|
          assert File.file?(File.join(plugin_root, rel)), "#{file}: #{rel} does not exist"
        end
      end
    end
  end

  def test_shipped_scripts_are_executable_ruby_that_compiles
    scripts = Dir.glob(File.join(REPO, "*/{scripts,skills/*/scripts}/*"))
    refute_empty scripts
    scripts.each do |script|
      assert File.executable?(script), "#{script} must be executable"
      assert_equal "#!/usr/bin/env ruby\n", File.open(script, &:gets)
      _out, err, status = Open3.capture3(ruby_bin, "-c", script)
      assert status.success?, "#{script}: #{err}"
    end
  end

  def test_hook_scripts_parse_as_bash
    Dir.glob(File.join(REPO, "*/hooks/*.sh")).each do |script|
      _out, err, status = Open3.capture3(ENV.fetch("TEST_BASH", "bash"), "-n", script)
      assert status.success?, "#{script}: #{err}"
    end
  end

  def ruby_bin
    ENV.fetch("TEST_RUBY", RbConfig.ruby)
  end
end
