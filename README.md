# dotfiles

Cross-platform dotfiles for macOS (ARM) and Linux (x86_64). Nix for packages, zsh for shell.

## Install

```bash
# Linux (hands macOS over to mac-bootstrap.sh)
curl -fsSL https://raw.githubusercontent.com/jamierpond/.config/main/setup.sh | bash
# macOS
curl -fsSL https://raw.githubusercontent.com/jamierpond/.config/main/mac-bootstrap.sh | bash
# Windows (PowerShell)
irm https://raw.githubusercontent.com/jamierpond/.config/main/windows/setup.ps1 | iex
```

## Layout

```
~/.config/
├── zshrc, prompt.zsh, vi-mode.zsh   # Shell
├── claude/, codex/, agy/             # Shared agent instructions, memory, hooks, settings
├── bin/scripts/                      # Utility scripts + short aliases
├── nvim/                             # Neovim (lazy.nvim)
├── tmux/                             # Tmux (prefix: C-a)
├── flake.nix, home/, darwin/         # Nix
└── justfile                          # just switch / update / gc / claude-sync / agy-sync
```

Run `just claude-sync` and `just agy-sync` (plus `python3 bin/scripts/codex-config-dir-migrate.py` for Codex) after cloning to link shared instructions, hooks, per-repo memories, and CLI defaults across Claude Code, Antigravity, and Codex.

## Linux system config

Home-manager only reaches the user's home, so root-level config on Ubuntu (systemd units, /etc) comes from [system-manager](https://github.com/numtide/system-manager). A machine opts in by having a `systemConfigs.<hostname>` in `flake.nix`; on that machine `just switch` applies it after home-manager and asks for sudo. Machines without one are unaffected.

macprorack (`linux/macprorack.nix`) is on wifi only, and its Broadcom driver stops connecting after the router moves it between its 2.4 GHz and 5 GHz radios too often; only a reboot brings it back. The module keeps the `ba!` wifi connection on one band at every boot, and checks once a minute that the default gateway answers ping. After 15 failed checks in a row it reboots, once per outage: it reboots again only after the gateway has answered in between.

## Git policy

Whitelist `.gitignore` — everything ignored by default, explicitly track what you want.
