# CLAUDE.md

Guidance for Claude Code in this repository. Everything about the addon is in AGENTS.md, which is imported here. Add new notes there, not in this file, so the two cannot drift apart.

@AGENTS.md

## Before you change code

1. Read the source for the area you are changing. Notes can be out of date.
2. For a reported bug, get the current error or symptom before continuing an old investigation.
3. Keep the change focused and protect the working features around it.
4. Run a Lua 5.1 syntax check on changed files and `git diff --check`, then tell the author what still needs testing in game.
