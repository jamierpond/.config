{
  description = "Jamie's cross-platform Nix config";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # macOS system config (unused on Linux)
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Linux system config (systemd units, /etc) on Ubuntu. Its branch must match
    # nixpkgs's release (lib.trivial.release), or evaluation stops with an error.
    system-manager = {
      url = "github:numtide/system-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Neovim 0.12+ (tracks latest nightly).
    # Consumed via its prebuilt `packages.<system>.default` (see neovimOverlay
    # below), so its nixpkgs must NOT follow ours — the nix-community Cachix only
    # has binaries built against the overlay's own pinned nixpkgs.
    neovim-nightly-overlay.url = "github:nix-community/neovim-nightly-overlay";
  };

  outputs = { self, nixpkgs, home-manager, nix-darwin, system-manager, neovim-nightly-overlay, ... }:
    let
      lib = nixpkgs.lib;

      # Inject the overlay's PREBUILT neovim (cached in nix-community Cachix) as
      # pkgs.neovim. Using neovim-nightly-overlay.overlays.default instead would
      # re-derive neovim against our nixpkgs — a guaranteed cache miss that forces
      # a source build of bundled tree-sitter (whose cargo-vendor step 403s on
      # crates.io's User-Agent block).
      neovimOverlay = final: prev: {
        neovim = neovim-nightly-overlay.packages.${prev.stdenv.hostPlatform.system}.default;
      };

      overlays = [ neovimOverlay ];

      # Helper to make home-manager config for any system
      mkHome = { system, username, homeDirectory ? null }:
        home-manager.lib.homeManagerConfiguration {
          pkgs = import nixpkgs {
            inherit system;
            inherit overlays;
          };
          modules = [
            ./home
            {
              nixpkgs.config.allowUnfree = true;
              home.username = username;
              home.homeDirectory = if homeDirectory != null
                then homeDirectory
                else if nixpkgs.legacyPackages.${system}.stdenv.isDarwin
                  then "/Users/${username}"
                  else "/home/${username}";
            }
          ];
        };
    in
    {
      # Ubuntu config (standalone home-manager)
      homeConfigurations = {
        # Intel Mac Mini running Ubuntu
        "jamie@pondhq-mini" = mkHome {
          system = "x86_64-linux";
          username = "jamie";
        };

        # 2019 Mac Pro (rack) running Ubuntu, build server
        "jamiepond@macprorack" = mkHome {
          system = "x86_64-linux";
          username = "jamiepond";
        };

        # WSL on Windows
        "jamiepond@wsl" = mkHome {
          system = "x86_64-linux";
          username = "jamiepond";
        };

        # CI/Docker testing
        "jamie@ci" = mkHome {
          system = "x86_64-linux";
          username = "jamie";
        };
      };

      # Ubuntu system config (system-manager), applied by `just switch` on the
      # machine whose hostname matches
      systemConfigs = {
        macprorack = system-manager.lib.makeSystemConfig {
          modules = [ ./linux/macprorack.nix ];
        };
      };

      # Dev shells - available on all systems
      # Usage: nix develop .#<shell-name>
      devShells = let
        # Helper to make shells for a given system
        mkShells = system: let
          pkgs = nixpkgs.legacyPackages.${system};
          isLinux = pkgs.stdenv.isLinux;
        in {
          # Default shell with common dev tools
          default = pkgs.mkShell {
            name = "dev";
            packages = with pkgs; [
              git gh lazygit
              ripgrep fd fzf jq
              nodejs_22 pnpm
              python312 uv
              go
              trufflehog
            ];
            shellHook = ''
              echo "Dev shell ready"
            '';
          };

          # C/C++ development
          cpp = pkgs.mkShell {
            name = "cpp-dev";
            packages = with pkgs; [
              gcc clang llvm lld
              cmake ninja gnumake
              pkg-config
              gdb lldb
            ];
            shellHook = ''
              echo "C/C++ dev shell ready"
            '';
          };

          # Audio plugin development (JUCE-friendly)
          audio = pkgs.mkShell {
            name = "audio-dev";
            packages = with pkgs; [
              gcc clang cmake ninja pkg-config
              # Cross-platform audio libs
              libsndfile freetype
            ] ++ lib.optionals isLinux [
              # Linux-specific audio/X11/GTK deps for JUCE
              alsa-lib jack2
              xorg.libX11 xorg.libXext xorg.libXrender
              xorg.libXcursor xorg.libXinerama xorg.libXrandr
              gtk3 webkitgtk
            ];
            shellHook = ''
              echo "Audio dev shell ready (JUCE-compatible)"
            '';
          };
        } // (if isLinux then {
          # Ardour development (Linux only - uses GTK2/X11)
          ardour = pkgs.mkShell {
            name = "ardour-dev";
            nativeBuildInputs = [ pkgs.zsh ];
            packages = with pkgs; [
              python3 pkg-config wafHook
              gtk2 gtkmm2 glib glibmm cairomm pangomm atkmm
              jack2 alsa-lib libsndfile libsamplerate aubio
              rubberband vamp-plugin-sdk fftw fftwFloat
              lv2 lilv serd sord sratom suil
              boost libxml2 libxslt curl liblo taglib
              libusb1 readline libuuid libarchive
              xorg.libX11 xorg.libXext xorg.libXrender
              xorg.libXcursor xorg.libXi xorg.libXinerama
              gcc gnumake
            ];
            shellHook = ''
              echo "Ardour dev environment ready"
              echo "  ./waf configure && ./waf"
            '';
          };
        } else {});
      in {
        x86_64-linux = mkShells "x86_64-linux";
        aarch64-darwin = mkShells "aarch64-darwin";
        x86_64-darwin = mkShells "x86_64-darwin";
      };

      # macOS config (nix-darwin + home-manager integrated)
      darwinConfigurations = let
        mkDarwin = { system, extraModules ? [] }: nix-darwin.lib.darwinSystem {
          modules = [
            ./darwin
            {
              nixpkgs.hostPlatform = system;
              nixpkgs.overlays = overlays;
            }
            home-manager.darwinModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.backupFileExtension = "backup";
              home-manager.users.jamiepond = {
                imports = [ ./home ];
                home.username = "jamiepond";
                home.homeDirectory = "/Users/jamiepond";
              };
            }
          ] ++ extraModules;
        };
      in {
        # ARM Mac - MacBook (daily driver laptop)
        "daily-driver" = mkDarwin {
          system = "aarch64-darwin";
          extraModules = [{ networking.hostName = "daily-driver"; }];
        };
        # ARM Mac Mini
        "tamby" = mkDarwin {
          system = "aarch64-darwin";
          extraModules = [
            ./darwin/openclaw.nix
            ./darwin/server.nix
            { networking.hostName = "tamby"; }
          ];
        };
        # Intel Mac - headless server in cupboard
        "pondhq-server" = mkDarwin {
          system = "x86_64-darwin";
          extraModules = [
            ./darwin/server.nix
            { networking.hostName = "pondhq-server"; }
          ];
        };
      };
    };
}
