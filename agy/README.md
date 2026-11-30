# Antigravity (`agy`) configuration, shared across machines

`just agy-sync` (which runs `bin/scripts/agy-sync.py`) links Antigravity's global
customization paths under `~/.gemini` into this directory and `../claude`, while
leaving credentials, transcripts, caches, and databases in `~/.gemini` untracked:

- `~/.gemini/AGENTS.md` → `../claude/CLAUDE.md` (same global instructions as Claude and Codex, kept under Antigravity's 24 KB single-file limit).
- `~/.gemini/config/rules/` → `rules/` (`private-global.md` as `always_on` using Antigravity's `@[label](path)` inline expansion, keeping global + repository `AGENTS.md` well inside Antigravity's 24 KB per-file and 20K-token inline budgets).
- `~/.gemini/config/agents/` → `agents/` (`worker`, the heavy engineering subagent delegated to by the Gemini 4 Carbon High pilot).
- `~/.gemini/config/hooks.json` → `hooks.json` (`SessionStart` runs `bin/scripts/agy-session-start.py`, which refreshes `pond-app-docs.md`, reads recent `iac` messages, and injects the active repository's Claude `MEMORY.md` from `~/.config/claude/memory/` — resolving git worktrees back to their main checkout).
- `~/.gemini/antigravity-cli/settings.json` — sets the default pilot model to `Gemini 4 Carbon (High)` and ensures pond CLI tools (`iac`, `dv`, `ct`, `codehealth`, `lockstep`) are allowed without permission prompts.
