---
title: Remove the "Adding New MCPs" CLAUDE.md section (its skill file was removed)
---

The shared `mcp-setup.md` skill was removed from claude-skills, but the CLAUDE.md section
pointing at it was left behind. Every step checks first, so it is safe to re-run.

1. **CLAUDE.md section.** If `~/.claude/CLAUDE.md` contains the line `## Adding New MCPs`
   and `~/.claude/skills/mcp-setup.md` does not exist, back the file up to
   `~/.claude/CLAUDE.md.bak-mcp-setup`, then delete that line through the next line that
   is exactly `---` (inclusive). Keep the file's line endings.
2. **Skill link.** If `~/.claude/skills/mcp-setup.md` is a broken symlink, remove it.
3. Run `bash ~/.claude/.skill-repos/claude-skills/install.sh --mark-migration 0004`.
