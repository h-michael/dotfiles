#!/usr/bin/env bash
# check-cache.sh [host] — pre-switch cache check.
#
# Lists what building the host's system closure would compile
# locally instead of fetching from the binary cache. Locally
# defined packages (pkgs/, nix-upkeep) are expected here; stock
# nixpkgs packages are not — one appearing means some derivation
# diverged from the cache's build (see
# .den/kernel-cache-poisoning-2026-12-30.md). Heavy stock
# packages are flagged and make the script exit 1.
set -u
HOST="${1:-$(hostname -s)}"
TARGET=".#nixosConfigurations.${HOST}.config.system.build.toplevel"

OUT=$(nix build --dry-run "$TARGET" 2>&1) || {
  echo "$OUT" | tail -5
  echo "check-cache: evaluation/build dry-run failed for $HOST" >&2
  exit 2
}

BUILT=$(printf '%s\n' "$OUT" | awk '/derivations will be built:/{f=1;next} /will be fetched/{f=0} f && /^  \//{print $1}')
FETCHED=$(printf '%s\n' "$OUT" | awk '/paths will be fetched/{f=1;next} f && /^  \//{print $1}')
NB=$(printf '%s\n' "$BUILT" | grep -c . || true)
NF=$(printf '%s\n' "$FETCHED" | grep -c . || true)
echo "$HOST: $NB derivation(s) will be built, $NF path(s) will be fetched"

HEAVY='^(linux-[0-9]|linux-config|kmodigest|gcc-[0-9]|llvm-|clang-[0-9]|rustc-|cargo-|glibc-|binutils-|systemd-[0-9]|chromium-|electron-|firefox-|qtbase-|webkitgtk|ghc-[0-9]|go-[0-9]|nodejs-)'
FLAGGED=0
if [ "$NB" -gt 0 ]; then
  echo "will be built:"
  while IFS= read -r drv; do
    [ -n "$drv" ] || continue
    name=$(basename "$drv" .drv | sed 's/^[a-z0-9]*-//')
    # NixOS assembly glue is always built locally by design; only a
    # stock package's own derivation in this list is a divergence.
    if printf '%s' "$name" | grep -qE -- '-shrunk$|^initrd-'; then
      echo "    $name"
    elif printf '%s' "$name" | grep -qE "$HEAVY"; then
      echo "  ! $name   <-- stock package, should come from the cache"
      FLAGGED=1
    else
      echo "    $name"
    fi
  done <<< "$BUILT"
fi
[ "$FLAGGED" -eq 1 ] && exit 1
exit 0
