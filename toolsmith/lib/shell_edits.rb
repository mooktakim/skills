# frozen_string_literal: true

require "shellwords"

# Leaves out of a Bash command the edits that toolsmith-text-replace is not
# meant to replace, so the literal-replace family (families.json, "leave_out")
# matches only the plain ones. Shared by registry (the hook) and analyse (the
# counts). Left out:
#
#   - the text of a file the command writes (cat > file <<EOF): it is not run
#   - an in-place sed or perl, or a script, that works on temporary files only
#   - a Python or Ruby script that computes the text (index, slice, regex, loop)
#   - a Python or Ruby script that checks its own matches (assert, count, raise)
#
# What stays can miss its text and say nothing. Ruby 2.6+, standard library only.
module ShellEdits
  TEMP = %r{\A(?:/private)?/(?:tmp|var/folders)(?:/|\z)}.freeze
  # What may stand before the program in a simple command.
  LEAD = /\A[\s({]*(?:(?:do|then|else|time)\s+)?(?:\w+=\S*\s+)*/.freeze
  STRINGS = /'''.*?'''|""".*?"""|'(?:\\.|[^'\\\n])*'|"(?:\\.|[^"\\\n])*"/m.freeze
  PATHS = /\b(?:open|Path|(?:File|IO)\.\w+)\(\s*(['"])([^'"\n]+)\1|^\s*\w+\s*=\s*(['"])([^'"\s]*[\/.][^'"\s]*)\3\s*(?:;|$)/.freeze
  COMPUTES = /\.index\(|\.find\(|\w\[[^\]\n]*(?::|\.\.)[^\]\n]*\]|\bre\.\w+\(|\bfor\s+[\w, ()]+\s+in\b|\.each\b|\.scan\(|=~|\.g?sub!?\(\s*\//.freeze
  CHECKS = /\bassert\b|\.count\(|\braise\b|\babort\b|\bsys\.exit\b/.freeze

  Part = Struct.new(:text, :separator, :bodies)

  module_function

  # Where a simple command that starts at index start ends: at the first ; & | )
  # or newline outside quotes. The & of a redirection (2>&1, &>) does not end it.
  def segment_end(command, start)
    quote = nil
    i = start
    while i < command.length
      char = command[i]
      if quote
        quote = nil if char == quote
        i += 1 if char == "\\" && quote == '"'
      elsif char == "'" || char == '"'
        quote = char
      elsif char == "\\"
        i += 1
      elsif char == "&" && (command[i - 1] == ">" || command[i + 1] == ">")
        i += 1
        next
      elsif ";&|)\n".include?(char)
        return i
      end
      i += 1
    end
    command.length
  end

  # The simple commands of a Bash command, each with the character that ended it
  # and the bodies of its heredocs.
  def parts(command)
    list = []
    waiting = []
    i = 0
    while i < command.length
      j = segment_end(command, i)
      part = Part.new(command[i...j], command[j].to_s, [])
      list << part
      part.text.scan(/(?<!<)<<-?\s*(['"]?)(\w+)\1/) { |_, word| waiting << [part, word] }
      i = j + 1
      next unless part.separator == "\n"

      waiting.each do |owner, word|
        last = command.match(/^[ \t]*#{Regexp.escape(word)}[ \t]*(?:\n|\z)/, i)
        stop = last ? last.end(0) : command.length
        owner.bodies << command[i...stop]
        i = stop
      end
      waiting = []
    end
    list
  end

  def leave_out(command)
    vars = { "TMPDIR" => "/tmp" }
    dir = ""
    parts(command).map do |part|
      part.text.scan(/(?:\A|\s)(\w+)=(['"]?)([^\s'"]+)\2/) { |name, _, value| vars[name] = expand(value, vars) }
      program = File.basename(part.text.sub(LEAD, "")[/\A\S+/].to_s)
      dir = resolve(words(part.text)[1].to_s, dir, vars) if program == "cd"
      case program
      when "cat", "tee" then next part.text + part.separator
      when "sed", "perl" then next part.separator if temp?(edited_files(part.text), dir, vars)
      when /\A(?:python|ruby)[\d.]*\z/ then next part.separator if fine_script?(part, dir, vars)
      end
      part.text + part.separator + part.bodies.join
    end.join
  end

  def words(text)
    Shellwords.split(text.sub(LEAD, ""))
  rescue ArgumentError
    []
  end

  def expand(path, vars)
    path.gsub(/\$\{?(\w+)\}?/) { vars.fetch(Regexp.last_match(1), Regexp.last_match(0)) }
  end

  def resolve(path, dir, vars)
    path = expand(path, vars)
    path.start_with?("/", "~", "$") || dir.empty? ? path : File.join(dir, path)
  end

  def temp?(paths, dir, vars)
    !paths.empty? && paths.all? do |path|
      full = resolve(path, dir, vars)
      full =~ TEMP && !full.include?("/../")
    end
  end

  # The files of an in-place sed or perl.
  def edited_files(text)
    script = false
    skip = false
    files = words(text).drop(1).reject do |word|
      if skip
        skip = false
        next true
      end
      skip = script = true if word =~ /\A-\w*e\z/
      word.empty? || word =~ /\A(?:-|\d*[<>])/
    end
    script ? files : files.drop(1)
  end

  def fine_script?(part, dir, vars)
    script = part.bodies.join
    script = words(part.text).each_cons(2).select { |flag, _| flag =~ /\A-\w*[ce]\z/ }.map(&:last).join("\n") if script.empty?
    return false if script.empty?

    code = script.gsub(STRINGS, "''")
    code =~ COMPUTES || code =~ CHECKS || temp?(script.scan(PATHS).map { |found| found[1] || found[3] }, dir, vars)
  end
end
