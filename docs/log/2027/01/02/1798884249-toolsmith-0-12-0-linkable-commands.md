# 2027-01-02 toolsmith 0.12.0: commands can be linked into ~/.local/bin
- Goal: the user wants the toolsmith commands in `~/.local/bin`, already on PATH, so Claude Code and Codex use the same plain names.
- Changed: the shims in `bin/` resolve symlinks before they look for `libexec/shim`. The Codex hooks give a tool's plain name when a toolsmith shim of that name is first on PATH, otherwise its absolute path as before. The README has the one `ln -s` command.
- Decisions: links to the checkout, not copied binaries. Binaries go stale after each change, and the Claude Code hook would report them as name clashes. The cost is that a broken edit in the checkout breaks the commands everywhere until it is fixed.
- Failed / dead ends: in a read-only Codex sandbox the shim exited 127 with no message, because it always built in the temp directory. It now runs a current binary where it is, and says what to do when it cannot build.
