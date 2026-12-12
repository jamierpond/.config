{ config, pkgs, lib, ... }:

let
  # eacp's Linux build finds its libraries through pkg-config, and a .pc file
  # names others it requires (libcurl needs libidn2's). A profile links only the
  # packages listed, so this collects the listed ones' .pc files and those of
  # everything they propagate into one lib/pkgconfig.
  eacpLinuxPkgConfig = pkgs.runCommand "eacp-linux-pkgconfig" {
    nativeBuildInputs = [ pkgs.pkg-config ];
    buildInputs = with pkgs; [
      wayland wayland-protocols wayland-scanner libxkbcommon libdecor
      libxcb libxcb-cursor libxcb-wm libxau libxdmcp
      freetype harfbuzz fontconfig
      curl libidn2
      # Named only by the static query cmake's pkg_check_modules also runs.
      libffi libxcb-render-util libxcb-image glib pcre2 libsysprof-capture expat
    ];
  } ''
    mkdir -p $out/lib/pkgconfig
    IFS=:
    for directory in $PKG_CONFIG_PATH; do
      for file in "$directory"/*.pc; do
        if [ -e "$file" ]; then
          ln -sf "$file" $out/lib/pkgconfig/
        fi
      done
    done
  '';
in
{
  # Let home-manager manage itself
  programs.home-manager.enable = true;

  # Default editor: nvim everywhere. Set at the Nix level so non-interactive
  # shells and the generated set-environment get it too (overriding the
  # nix-darwin default of nano).
  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
    # iac's Claude Code plugin keeps the room's monitor running for the whole session.
    CLAUDE_CODE_PLUGIN_DIRS = "$HOME/projects/iac/claude-plugin";
  } // lib.optionalAttrs pkgs.stdenv.isLinux {
    # Nix cmake never looks in /usr, so point it at the profile's headers and libraries.
    CMAKE_PREFIX_PATH = "$HOME/.nix-profile";
  };

  # Packages to install
  home.packages = with pkgs; [
    # ==========================================================================
    # CLI essentials
    # ==========================================================================
    ripgrep
    fd
    fzf
    jq
    yq-go           # yq for YAML (Mike Farah's Go implementation)
    tree
    htop
    btop
    wget
    curl
    rsync
    unzip
    zip
    file
    watch
    entr             # run commands on file change
  ] ++ lib.optionals stdenv.isLinux [
    killall          # psmisc - Linux only (macOS has /usr/bin/killall)
  ] ++ [

    # ==========================================================================
    # Dev tools
    # ==========================================================================
    git
    git-lfs
    git-secret
    gnupg            # gpg — commit signing, git-secret backend
    gh
    graphite-cli   # gt - stacked git changes
    lazygit
    neovim
    tmux
    ranger
    # delta is provided by programs.delta below

    # ==========================================================================
    # Languages & runtimes
    # ==========================================================================
    # Node.js
    nodejs_22
    pnpm
    yarn

    # Python
    python312
    uv               # fast python package manager

    # Go
    go
    gopls            # Go language server
    golangci-lint    # Go linter (pre-built, avoids CGO linking issues)
    (lib.setPrio 10 gotools)  # goimports, godoc, etc. (low prio to avoid /bin/play conflict with sox)
    delve            # Go debugger

    # .NET — removed: dotnet-sdk_10 pulls in Swift/LLVM source builds on macOS.
    # Install manually: brew install dotnet-sdk, or use a flake devShell per-project.

    # Rust
    rustup           # manages rust toolchains, provides cargo

    # ==========================================================================
    # Build tools & compilers
    # ==========================================================================
    just             # command runner for project tasks
    gnumake
    # cmake comes from brew (darwin/default.nix): the Nix store's bundled
    # MacOSXBundleInfo.plist.in is 0444 and cmake preserves template perms,
    # so every generated macOS bundle Info.plist is born read-only.
    ninja            # fast build system
    bazel
    pkg-config
    protobuf         # protoc

    # C/C++ toolchain. On macOS only clang-format is taken from clang-tools:
    # Apple ships clangd (/usr/bin/clangd, matched to the Xcode SDK), and the
    # Nix clangd injects Nix libc++/libSystem headers on top of -isysroot,
    # producing bogus diagnostics in SDK-based projects.
    (if stdenv.isDarwin then
      runCommand "clang-format-only" { } ''
        mkdir -p $out/bin
        ln -s ${clang-tools}/bin/clang-format $out/bin/clang-format
      ''
    else clang-tools)
  ] ++ lib.optionals stdenv.isLinux [
    # llvm/lld on Linux only — on macOS they shadow Apple's dsymutil/linker and break Swift builds
    llvm
    lld
    _1password-cli  # `op`; macOS gets it from the Homebrew cask in darwin/default.nix
    cmake            # macOS takes cmake from brew, see above
    gcc
    (lib.hiPrio clang)  # both ship cc/c++; clang wins
    curl.dev         # libcurl headers
    curl.out         # libcurl.so; plain `curl` installs only the binary
    eacpLinuxPkgConfig  # Wayland, xcb, FreeType, HarfBuzz, fontconfig for eacp
    google-cloud-sdk
    lldb             # tamber-web `just symbolicate` reads Windows minidumps with it
    libarchive       # bsdtar: tamber-web `just symbolicate` unpacks symbol zips with it
    tailscale        # Mesh VPN; macOS runs it as services.tailscale in darwin/default.nix
  ] ++ [

    # ==========================================================================
    # Document typesetting
    # ==========================================================================
    (texlive.combine {
      inherit (texlive) scheme-medium
        preprint        # fullpage
        titlesec
        enumitem
        fontawesome5;
    })

    # ==========================================================================
    # Media & misc
    # ==========================================================================
    ffmpeg
    sox
    imagemagick

    # ==========================================================================
    # Cloud & infrastructure
    # ==========================================================================
    cloudflared      # Cloudflare tunnel
    # vercel         # not in nixpkgs - install via npm
    docker           # Docker CLI
    docker-compose   # Docker Compose
    colima           # Lightweight Docker runtime for macOS
    mongosh          # MongoDB Shell
    mongodb-tools    # mongodump, mongorestore, mongoexport, mongoimport, etc.

    # ==========================================================================
    # Nice to have
    # ==========================================================================
    bat              # better cat
    eza              # better ls
    zoxide           # smart cd
    tldr             # simplified man pages
    hyperfine        # benchmarking
    tokei            # code stats
    dust             # better du
    duf              # better df
    procs            # better ps
    sd               # better sed
    choose           # better cut
    difftastic       # structural diff
    glow             # terminal markdown renderer
  ];

  # Git config
  programs.git = {
    enable = true;
    lfs.enable = true;
    settings = {
      user.name = "Jamie Pond";
      user.email = "jamiepond259@gmail.com";
      init.defaultBranch = "main";
      core.editor = "nvim";
      core.hooksPath = "~/.config/git/hooks";
      credential.helper = "${pkgs.gh}/bin/gh auth git-credential";
      push.autoSetupRemote = true;
      branch.autoSetupMerge = false;
      pull.rebase = false;
    };
  };

  # Delta (better git diffs)
  programs.delta = {
    enable = true;
    options = {
      navigate = true;
      side-by-side = true;
      line-numbers = true;
    };
  };

  # Zsh config
  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;

    # Source your existing config (gradual migration)
    initContent = ''
      # Disable terminal bell
      unsetopt BEEP

      # Source existing config if it exists
      [[ -f ~/.config/zshrc ]] && source ~/.config/zshrc
    '';

    shellAliases = {
      # Modern replacements (these take priority over any zshrc defaults)
      ll = "eza -la";
      ls = "eza -a";
      la = "eza -a";
      cat = "bat";
      lg = "lazygit";

      # Nix shortcuts
      nrs = "cd ~/.config && just switch && cd -";  # nix rebuild switch
      nfu = "nix flake update";                     # update flake inputs
      ngc = "nix-collect-garbage -d";               # garbage collect
    };
  };

  # Fzf integration
  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };

  # Zoxide (smart cd)
  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
  };

  # Direnv - auto-load dev shells when entering directories
  # Usage: echo "use flake" > .envrc && direnv allow
  programs.direnv = {
    enable = true;
    enableZshIntegration = true;
    nix-direnv.enable = true;  # faster nix integration
  };

  # Clone bodgolt if not present
  home.activation.cloneBodgolt = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -d "$HOME/projects/bodgolt" ]; then
      mkdir -p "$HOME/projects"
      ${pkgs.git}/bin/git clone https://github.com/jamierpond/bodgolt.git "$HOME/projects/bodgolt"
    fi
  '';

  # The Cloudflare CLI (npm package "cf") is not in nixpkgs, and the Nix store is read-only, so it goes in ~/.local
  home.activation.installCloudflareCommandLine = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if [ ! -x "$HOME/.local/bin/cf" ]; then
      PATH="${pkgs.nodejs_22}/bin:$PATH" ${pkgs.nodejs_22}/bin/npm install --global cf --prefix "$HOME/.local"
    fi
  '';

  # Home-manager state version (don't change after initial setup)
  home.stateVersion = "24.05";
}
