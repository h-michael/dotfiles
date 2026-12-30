#!/usr/bin/env sh
# Initial switch entrypoint for machines where make is not installed yet.
set -eu

repo_root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
cd -- "$repo_root"

if ! command -v nix >/dev/null 2>&1; then
  printf '%s\n' "nix is not installed. Install Nix first (e.g. Determinate Nix Installer on macOS), then re-run this script." >&2
  exit 1
fi

export NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG
}extra-experimental-features = nix-command flakes"

case "$(uname -s)" in
  Darwin)
    export DARWIN_USERNAME="${DARWIN_USERNAME:-$(id -un)}"
    if command -v make >/dev/null 2>&1; then
      exec make switch
    else
      exec nix run --inputs-from . nixpkgs#gnumake -- switch
    fi
    ;;
  Linux)
    if [ ! -f /etc/NIXOS ]; then
      printf '%s\n' "Unsupported Linux distribution: only NixOS is configured." >&2
      exit 1
    fi
    host="${1:-$(hostname -s)}"
    exec nixos-rebuild switch --sudo --flake ".#${host}"
    ;;
  *)
    printf '%s\n' "Unsupported OS: $(uname -s)" >&2
    exit 1
    ;;
esac
