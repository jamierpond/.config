#!/usr/bin/env bash
#
# Bootstrap a fresh Ubuntu machine to a fully working dev environment.
# On macOS this hands over to mac-bootstrap.sh.
# Run: curl -fsSL https://raw.githubusercontent.com/jamierpond/.config/main/setup.sh | bash
#
# Or locally: ./setup.sh
#
set -euo pipefail

# Source Nix if already installed (needed for Docker where each RUN is a new shell)
if [[ -f "$HOME/.nix-profile/etc/profile.d/nix.sh" ]]; then
  . "$HOME/.nix-profile/etc/profile.d/nix.sh"
elif [[ -f "/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh" ]]; then
  . "/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh"
fi

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

info() { echo -e "${GREEN}[INFO]${NC} $1"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

# =============================================================================
# Config
# =============================================================================

DOTFILES_REPO="https://github.com/jamierpond/.config.git"
DOTFILES_DIR="$HOME/.config"
PROJECTS_DIR="$HOME/projects"

# Repos to clone (path:repo_url)
REPOS=(
  "yapi:https://github.com/jamierpond/yapi.git"
)

# =============================================================================
# Checks
# =============================================================================

info "Starting bootstrap..."

if [[ "$OSTYPE" == "darwin"* ]]; then
  info "Detected macOS, handing over to mac-bootstrap.sh"
  MAC_BOOTSTRAP="$(dirname "${BASH_SOURCE[0]:-}")/mac-bootstrap.sh"
  if [[ -f "$MAC_BOOTSTRAP" ]]; then
    exec bash "$MAC_BOOTSTRAP"
  fi
  exec bash -c "$(curl -fsSL https://raw.githubusercontent.com/jamierpond/.config/main/mac-bootstrap.sh)"
fi

[[ -f /etc/os-release ]] || error "Unsupported OS"
info "Detected Linux"

# =============================================================================
# Install Nix
# =============================================================================

if command -v nix &> /dev/null; then
  info "Nix already installed: $(nix --version)"
else
  info "Installing Nix..."

  # Detect if we're in Docker/container (no systemd)
  IS_CONTAINER=false
  if [[ -f /.dockerenv ]] || [[ ! -d /run/systemd/system ]]; then
    IS_CONTAINER=true
  fi

  # Use Determinate Systems installer - better maintained, works everywhere
  if [[ "$IS_CONTAINER" == true ]]; then
    info "Container detected, using Determinate installer (no daemon)..."
    curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install linux --no-confirm --init none
  else
    info "Installing Nix via Determinate installer..."
    curl --proto '=https' --tlsv1.2 -sSf -L https://install.determinate.systems/nix | sh -s -- install --no-confirm
  fi

  # Source nix
  if [[ -f "$HOME/.nix-profile/etc/profile.d/nix.sh" ]]; then
    . "$HOME/.nix-profile/etc/profile.d/nix.sh"
  elif [[ -f "/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh" ]]; then
    . "/nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh"
  fi
fi

# Enable flakes (if not already enabled above)
mkdir -p "$HOME/.config/nix"
if ! grep -q "experimental-features" "$HOME/.config/nix/nix.conf" 2>/dev/null; then
  info "Enabling Nix flakes..."
  echo "experimental-features = nix-command flakes" >> "$HOME/.config/nix/nix.conf"
fi

# =============================================================================
# Clone dotfiles
# =============================================================================

if [[ -d "$DOTFILES_DIR/.git" ]]; then
  info "Dotfiles already cloned at $DOTFILES_DIR"
  cd "$DOTFILES_DIR"
  git pull || warn "Could not pull latest dotfiles"
else
  info "Cloning dotfiles..."
  # Backup existing .config if it exists
  if [[ -d "$DOTFILES_DIR" ]]; then
    warn "Backing up existing $DOTFILES_DIR to $DOTFILES_DIR.bak"
    mv "$DOTFILES_DIR" "$DOTFILES_DIR.bak"
  fi
  git clone "$DOTFILES_REPO" "$DOTFILES_DIR"
  cd "$DOTFILES_DIR"
fi

# =============================================================================
# Clone project repos
# =============================================================================

info "Setting up project repos..."
mkdir -p "$PROJECTS_DIR"

for repo_spec in "${REPOS[@]}"; do
  name="${repo_spec%%:*}"
  url="${repo_spec#*:}"
  target="$PROJECTS_DIR/$name"

  if [[ -d "$target" ]]; then
    info "  $name already exists"
  else
    info "  Cloning $name..."
    git clone "$url" "$target" || warn "Could not clone $name"
  fi
done

# =============================================================================
# Apply home-manager config
# =============================================================================

info "Applying home-manager configuration..."

# Determine the flake config to use
HOSTNAME=$(hostname)
FLAKE_CONFIG="$USER@$HOSTNAME"

# Check if this host has a config, otherwise use CI config
if ! nix flake show --json 2>/dev/null | grep -q "\"$FLAKE_CONFIG\""; then
  warn "No config for $FLAKE_CONFIG, using jamie@ci"
  FLAKE_CONFIG="jamie@ci"
fi

info "Running home-manager..."
nix run home-manager -- switch --flake ".#$FLAKE_CONFIG"

# =============================================================================
# Post-install
# =============================================================================

info "Running post-install steps..."

PYTHON_BIN="$(command -v python3 || true)"
if [[ -z "$PYTHON_BIN" && -x "$HOME/.nix-profile/bin/python3" ]]; then
  PYTHON_BIN="$HOME/.nix-profile/bin/python3"
fi
if [[ -n "$PYTHON_BIN" ]]; then
  info "Syncing Antigravity config..."
  "$PYTHON_BIN" "$DOTFILES_DIR/bin/scripts/agy-sync.py" || warn "Could not sync Antigravity config (re-run: just agy-sync)"
fi

# Set zsh as default shell if not already
if [[ "$SHELL" != *"zsh"* ]]; then
  ZSH_PATH="$HOME/.nix-profile/bin/zsh"
  if [[ -x "$ZSH_PATH" ]]; then
    info "Setting zsh as default shell..."
    if ! grep -q "$ZSH_PATH" /etc/shells 2>/dev/null; then
      echo "$ZSH_PATH" | sudo tee -a /etc/shells > /dev/null || warn "Could not add zsh to /etc/shells"
    fi
    chsh -s "$ZSH_PATH" || warn "Could not change shell (run: chsh -s $ZSH_PATH)"
  fi
fi

# Linux desktops without a battery are servers here: never sleep. Waking from
# suspend breaks USB on the T2 Mac Pro, and nothing is reachable while asleep.
# Masking sleep.target also stops GNOME's idle suspend.
has_battery() { compgen -G '/sys/class/power_supply/BAT*' > /dev/null; }
if [[ -d /run/systemd/system ]] && ! has_battery && ! grep -qi microsoft /proc/version; then
  info "Disabling sleep (no battery, so this is a server)..."
  sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target \
    || warn "Could not disable sleep"
fi

# =============================================================================
# Done
# =============================================================================

echo ""
info "=========================================="
info " Bootstrap complete!"
info "=========================================="
echo ""
echo "Next steps:"
echo "  1. Restart your terminal (or run: exec zsh)"
echo "  2. Verify with: cd ~/.config && just info"
echo ""
