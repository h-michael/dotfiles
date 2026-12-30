{
  description = "h-michael's NixOS and dotfiles managed with Nix Flakes";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixpkgs-unstable";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    plasma-manager = {
      url = "github:nix-community/plasma-manager/trunk";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    xremap-flake = {
      url = "github:xremap/nix-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    tmux-copy-pane = {
      url = "github:h-michael/tmux-copy-pane";
      flake = false;
    };

    # Paseo follows nixpkgs-unstable: upstream builds against unstable.
    # Upstream pins an npm deps hash, so an unstable bump can break this
    # build until upstream catches up.
    paseo = {
      url = "github:getpaseo/paseo";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };

    # Private companion config: modules that are not published.
    dotfiles-private.url = "git+https://github.com/h-michael/dotfiles-private.git";

    disko = {
      url = "github:nix-community/disko/latest";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    microvm = {
      url = "github:microvm-nix/microvm.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hermes-agent.url = "github:NousResearch/hermes-agent";

    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-unstable,
      home-manager,
      darwin,
      tmux-copy-pane,
      ...
    }@inputs:
    let
      # Linux username
      username = "h-michael";
      # macOS username (from environment variable, requires --impure)
      darwinUsername =
        let
          envUser = builtins.getEnv "DARWIN_USERNAME";
        in
        if envUser != "" then
          envUser
        else
          throw "DARWIN_USERNAME environment variable is required. Set it before running.";
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
      # Single overlay list for every pkgs instance, so no configuration
      # silently misses one.
      sharedOverlays = [
        self.overlays.unstable
        self.overlays.custom-packages
      ];

      mkNixosHost =
        hostName: hostPath:
        nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          specialArgs = {
            inherit inputs username;
          };
          modules = [
            hostPath

            # xremap as a NixOS module (replaces hand-rolled user systemd
            # services for Hyprland/niri/KDE binaries; configured in the
            # host module via services.xremap)
            inputs.xremap-flake.nixosModules.default

            inputs.nix-index-database.nixosModules.nix-index

            { nixpkgs.overlays = sharedOverlays; }

            # Home Manager as NixOS module
            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              # Plasma writes files like ~/.gtkrc-2.0 on session start that
              # then collide with home-manager's managed copies. Auto-backup
              # rather than aborting activation, and silently replace any
              # stale backup left from a previous activation cycle.
              home-manager.backupFileExtension = "hm-backup";
              home-manager.overwriteBackup = true;
              home-manager.users.${username} = import ./home/linux.nix;
              home-manager.sharedModules = [
                inputs.plasma-manager.homeModules.plasma-manager
              ];
              home-manager.extraSpecialArgs = {
                inherit inputs username hostName;
              };
            }
          ];
        };
    in
    {
      # Overlays
      overlays = {
        # pkgs.unstable: one nixpkgs-unstable instance per pkgs, inheriting
        # its config so the unfree policy is decided in one place.
        unstable = final: prev: {
          unstable = import nixpkgs-unstable {
            inherit (final.stdenv.hostPlatform) system;
            inherit (final) config;
          };
        };
        custom-packages = final: prev: {
          # nix-upkeep-managed packages, exposed as pkgs.upkeep.*.
          upkeep = {
            cica-font = final.callPackage ./pkgs/cica-font.nix { };
            mise = final.callPackage ./pkgs/mise.nix { };
            llama-cpp-vulkan = final.callPackage ./pkgs/llama-cpp.nix { backend = "vulkan"; };
            llama-cpp-rocm = final.callPackage ./pkgs/llama-cpp.nix { backend = "rocm"; };
            loom = final.callPackage ./pkgs/loom.nix { };
            deepseek-harness = final.callPackage ./pkgs/deepseek-harness/package.nix { };
          }
          // (import ./pkgs/sources.nix { pkgs = final; });
        };
      };

      # NixOS configurations
      nixosConfigurations = {
        ms-s1-max = mkNixosHost "ms-s1-max" ./hosts/ms-s1-max;
        t495s = mkNixosHost "t495s" ./hosts/t495s;
      };

      # nix-darwin configurations for macOS (system only, home-manager is standalone)
      darwinConfigurations.darwin = darwin.lib.darwinSystem {
        system = "aarch64-darwin";
        specialArgs = {
          inherit inputs;
          username = darwinUsername;
        };
        modules = [
          ./hosts/darwin

          { nixpkgs.overlays = sharedOverlays; }
        ];
      };

      # Standalone Home Manager for macOS
      homeConfigurations = {
        # macOS (Apple Silicon)
        darwin = home-manager.lib.homeManagerConfiguration {
          pkgs = import nixpkgs {
            system = "aarch64-darwin";
            overlays = sharedOverlays;
            # copilot-language-server carries an unfree license; scope the
            # exception to just that package rather than allowing unfree
            # broadly.
            config.allowUnfreePredicate = pkg: pkg.pname or "" == "copilot-language-server";
          };
          extraSpecialArgs = {
            inherit inputs;
          };
          modules = [
            ./home/darwin.nix
            {
              home.username = darwinUsername;
              home.homeDirectory = "/Users/${darwinUsername}";
            }
          ];
        };
      };

      # Formatter for `nix fmt`
      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt);

      # Custom packages on their own, so nix-upkeep can
      # build-verify a single package with `nix build .#<pkg>`.
      packages = forAllSystems (
        system:
        let
          pkgs = import nixpkgs {
            inherit system;
            overlays = [ self.overlays.custom-packages ];
          };
        in
        {
          inherit (pkgs.upkeep)
            mise
            cica-font
            argo-rollouts
            tombi
            ;
        }
        // nixpkgs.lib.optionalAttrs (system == "x86_64-linux") {
          inherit (pkgs.upkeep) llama-cpp-vulkan llama-cpp-rocm;
          inherit (pkgs.upkeep) loom;
        }
        // nixpkgs.lib.optionalAttrs (system == "x86_64-linux" || system == "aarch64-linux") {
          inherit (pkgs.upkeep) deepseek-harness arduino-language-server;
        }
      );

      # Development shell
      devShells = forAllSystems (system: {
        default = nixpkgs.legacyPackages.${system}.mkShell {
          packages = with nixpkgs.legacyPackages.${system}; [
            nil
            nixfmt
            curl
            jq
          ];
        };
      });
    };
}
