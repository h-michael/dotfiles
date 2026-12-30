.PHONY: switch build test update pkg-update clean nix-gc help setup news diff \
	brew-update brew-outdated brew-info brew-upgrade brew-check \
	determinate-check determinate-upgrade cache-check

# Host auto-detection
UNAME_S := $(shell uname -s)
ifeq ($(UNAME_S),Darwin)
  HOST := darwin
else ifeq ($(shell test -f /etc/NIXOS && echo yes),yes)
  HOST := nix
else
  HOST := unsupported
endif

NIXOS_HOST ?= $(shell hostname -s)

# Default target
help:
	@echo "Commands (detected host: $(HOST)):"
	@echo "  make switch         - Rebuild and switch configuration"
	@echo "  make build          - Build without switching"
	@echo "  make test           - Test configuration (dry-run)"
	@echo "  make diff           - Show package changes (requires nvd)"
	@echo ""
	@echo "Setup:"
	@echo "  make setup          - Install git hooks (lefthook)"
	@echo ""
	@echo "Maintenance:"
	@echo "  make update         - Update flake inputs"
	@echo "  make pkg-update     - Update custom packages (nix-upkeep)"
	@echo "                        Or a single one: make pkg-update PKG=mise"
	@echo "  make cache-check    - List what a switch would build locally instead of fetching"
	@echo "  make clean          - Remove old generations"
	@echo "  make nix-gc         - Garbage collect nix store"
	@echo "                        Or keep latest NixOS generations (KEEP=15)"
	@echo "                        Or remove generations older than a period (OLDER=14d)"
	@echo "  make news           - Show home-manager news"
ifeq ($(HOST),darwin)
	@echo ""
	@echo "Homebrew (cask audit workflow):"
	@echo "  make brew-check     - Refresh tap metadata, then list outdated casks"
	@echo "  make brew-update    - brew update (refresh tap metadata only)"
	@echo "  make brew-outdated  - brew outdated --cask --verbose"
	@echo "  make brew-info CASK=<name>    - brew info --cask <name>"
	@echo "  make brew-upgrade CASK=<name> - brew upgrade --cask <name>"
	@echo ""
	@echo "Determinate Nix:"
	@echo "  make determinate-check   - Show the installed and latest versions"
	@echo "  make determinate-upgrade - Upgrade to the latest stable version"
endif

# Main targets with inlined platform logic
ifeq ($(HOST),darwin)

switch:
	@if command -v darwin-rebuild >/dev/null 2>&1; then \
		sudo DARWIN_USERNAME="$$DARWIN_USERNAME" darwin-rebuild switch --flake .#darwin --impure ; \
	else \
		sudo DARWIN_USERNAME="$$DARWIN_USERNAME" nix run --inputs-from . darwin#darwin-rebuild -- switch --flake .#darwin --impure ; \
	fi
	@if command -v home-manager >/dev/null 2>&1; then \
		home-manager switch --flake .#darwin --impure ; \
	else \
		nix run --inputs-from . home-manager -- switch --flake .#darwin --impure ; \
	fi

build:
	nix build .#darwinConfigurations.darwin.system --impure -o result-system
	nix build .#homeConfigurations.darwin.activationPackage --impure -o result-home

test:
	nix build .#darwinConfigurations.darwin.system --dry-run --impure
	nix build .#homeConfigurations.darwin.activationPackage --dry-run --impure

diff: build
	@echo "=== System differences ==="
	@nvd diff /run/current-system ./result-system
	@echo ""
	@echo "=== Home Manager differences ==="
	@nvd diff $$(readlink -f ~/.local/state/nix/profiles/home-manager) ./result-home

# Homebrew cask audit workflow
brew-update:
	brew update

brew-outdated:
	brew outdated --cask --verbose

brew-check: brew-update brew-outdated

brew-info:
	@test -n "$(CASK)" || { echo "Usage: make brew-info CASK=<name>"; exit 1; }
	brew info --cask $(CASK)

brew-upgrade:
	@test -n "$(CASK)" || { echo "Usage: make brew-upgrade CASK=<name>"; exit 1; }
	brew upgrade --cask $(CASK)

# Determinate Nix
determinate-check:
	determinate-nixd version

determinate-upgrade:
	sudo DETSYS_IDS_TELEMETRY=disabled determinate-nixd upgrade

else ifeq ($(HOST),nix)

switch:
	nixos-rebuild switch --sudo --flake .#$(NIXOS_HOST)

build:
	nixos-rebuild build --flake .#$(NIXOS_HOST)

test:
	nixos-rebuild dry-activate --sudo --flake .#$(NIXOS_HOST)

diff: build
	@nvd diff /run/current-system ./result

else

switch build test diff:
	@echo "Unsupported host: only macOS and NixOS are configured" >&2; exit 1

endif

# Maintenance
update:
	nix flake update

pkg-update:
	@if [ -n "$(PKG)" ]; then \
		if [ -n "$(VERSION)" ]; then \
			nix-upkeep update "$(PKG)" --version "$(VERSION)"; \
		else \
			nix-upkeep update "$(PKG)"; \
		fi; \
	else \
		nix-upkeep update --all; \
	fi

cache-check:
	./check-cache.sh $(NIXOS_HOST)

clean:
	sudo nix-collect-garbage -d

nix-gc:
	@if [ -n "$(KEEP)" ]; then \
		if [ ! -f /etc/NIXOS ]; then \
			echo "nix-gc KEEP is for NixOS system generations only"; \
			exit 1; \
		fi; \
		echo "Keeping latest $(KEEP) NixOS system generations..."; \
		sudo nix-env --profile /nix/var/nix/profiles/system --delete-generations +$(KEEP); \
		sudo nix-collect-garbage; \
	elif [ -n "$(OLDER)" ]; then \
		echo "Removing system generations older than $(OLDER)..."; \
		sudo nix-collect-garbage --delete-older-than $(OLDER); \
		echo "Removing user generations older than $(OLDER)..."; \
		nix-collect-garbage --delete-older-than $(OLDER); \
	else \
		nix store gc; \
	fi

# Setup
setup:
	lefthook install
	@echo "Git hooks installed successfully"

# Home Manager news
news:
	@case "$$(uname -s)" in \
		Darwin) home-manager --flake .#darwin --impure news ;; \
		Linux) echo "home-manager news is only wired for standalone configs in this repo" ;; \
	esac
