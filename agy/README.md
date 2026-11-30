# Antigravity (`agy`) configuration, shared across machines

`just agy-sync` (which runs `bin/scripts/agy-sync.py`) links Antigravity's global
customization paths under `~/.gemini` into this directory and `../claude`, while
leaving credentials, transcripts, caches, and databases in `~/.gemini` untracked:

- `~/.gemini/AGENTS.md` → `../claude/CLAUDE.md` (same global instructions as Claude and Codex, kept strictly under Antigravity's 24,000-byte single-file limit).
- `~/.gemini/config/rules/` → `rules/` (`private-global.md` as `always_on` using Antigravity's `@[label](path)` inline expansion, keeping global + repository `AGENTS.md` inside Antigravity's 24 KB per-file and 20K-token inline budgets).
- `~/.gemini/config/agents/` → `agents/` (`worker` with `model: inherit` and explicit file, search, task, command, and web tools).
- `~/.gemini/config/hooks.json` → `hooks.json` (`SessionStart` runs `bin/scripts/agy-session-start.py`, which refreshes `pond-app-docs.md`, reads recent `iac` messages, and injects the active repository's `MEMORY.md` from `~/.config/claude/memory/`, resolving git worktrees back to their main checkout).
- `~/.gemini/antigravity-cli/settings.json` — sets the default pilot model to `Gemini 4 Carbon (High)`, seeds non-intrusive preferences from `../claude/settings.json` via `setdefault` (`theme: "dark"` → `colorScheme: "dark"`, `inputNeededNotifEnabled: true` → `notifications: true`), and allows pond CLI tools (`iac`, `dv`, `ct`, `codehealth`, `lockstep`) without permission prompts.

## Delegation on Gemini 4

The interactive pilot runs on `Gemini 4 Carbon (High)` and delegates multi-file edits, config audits, refactors, scripts, debugging, and reviews rather than implementing inline:

- To run workers on Gemini 4 Neon, either use `/swarm` (`swarm` tool `model: "gemini-4-neon-xhigh"`, or `"gemini-4-neon-high"` for small slices, with verifiers on `"gemini-4-neon-high"` or `"gemini-4-carbon-high"`) or launch a headless worker with `agy -p "<brief>" --model gemini-4-neon-xhigh --dangerously-skip-permissions`.
- When delegating with `invoke_subagent` or `run_workflow`, pass `TypeName: "self"` or `"worker"` with `Model: "inherit"` so the subagent stays on Gemini 4 (`Model: "flash"` on `research` for fast read-only sweeps). Never pass `Model: "pro"` (or `model: pro` in `agent.md`), which silently routes the subagent to `gemini-3.1-pro-preview`.

## Pouring learnings back into `~/.config`

Never strand learnings in `~/.gemini/*/knowledge`. Record durable repository guidance in the repository's `AGENTS.md` or `docs/`, per-repository feedback memories in `~/.config/claude/memory/<repo>/` (plus `MEMORY.md`, running `just -f ~/.config/justfile claude-sync` when linking a new repo), and cross-project rules, tools, or scripts directly in `~/.config`.
