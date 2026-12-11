#!/usr/bin/env bash
# Update a custom package (pkgs/sources.json) to a new upstream
# GitHub release: resolve the version, prefetch every asset, rewrite
# version + hashes in sources.json, and verify with nix build.
#
# Usage:
#   scripts/update-pkg.sh [--check] <pkg> [version]
#   scripts/update-pkg.sh [--check] --all
#
# <pkg> is a key of pkgs/sources.json. Without an
# explicit version, the latest GitHub release is used. --check only
# reports whether an update is available.
set -euo pipefail

cd "$(dirname "$0")/.."
SOURCES="pkgs/sources.json"

for cmd in nix jq curl; do
  command -v "$cmd" >/dev/null 2>&1 || {
    echo "error: $cmd not found (run inside 'nix develop')" >&2
    exit 1
  }
done

check_only=0
target=""
version_arg=""
while [ $# -gt 0 ]; do
  case "$1" in
    --check) check_only=1 ;;
    --all) target="--all" ;;
    -*) echo "error: unknown option $1" >&2; exit 1 ;;
    *)
      if [ -z "$target" ]; then target="$1";
      elif [ -z "$version_arg" ]; then version_arg="$1";
      else echo "error: too many arguments" >&2; exit 1; fi
      ;;
  esac
  shift
done
[ -n "$target" ] || {
  echo "usage: update-pkg.sh [--check] (<pkg> [version] | --all)" >&2
  exit 1
}

expand_url() {
  # $1=urlTemplate $2=repo $3=tag $4=version $5=name
  local url="$1"
  url="${url//\{repo\}/$2}"
  url="${url//\{tag\}/$3}"
  url="${url//\{version\}/$4}"
  url="${url//\{name\}/$5}"
  printf '%s' "$url"
}

update_one() {
  local pkg="$1" want_version="$2"
  local repo tag_prefix fetcher current template new_version tag
  repo=$(jq -r --arg p "$pkg" '.[$p].repo' "$SOURCES")
  tag_prefix=$(jq -r --arg p "$pkg" '.[$p].tagPrefix' "$SOURCES")
  fetcher=$(jq -r --arg p "$pkg" '.[$p].fetcher' "$SOURCES")
  current=$(jq -r --arg p "$pkg" '.[$p].version' "$SOURCES")
  template=$(jq -r --arg p "$pkg" '.[$p].urlTemplate' "$SOURCES")

  if [ -n "$want_version" ]; then
    new_version="$want_version"
  else
    local auth=()
    if [ -n "${GITHUB_TOKEN:-}" ]; then
      auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
    fi
    local tag_name
    tag_name=$(curl -fsSL "${auth[@]}" "https://api.github.com/repos/$repo/releases/latest" | jq -r .tag_name)
    case "$tag_name" in
      "$tag_prefix"*) ;;
      *) echo "$pkg: unexpected tag '$tag_name' (prefix '$tag_prefix' expected)" >&2; return 1 ;;
    esac
    new_version="${tag_name#"$tag_prefix"}"
  fi

  if [ "$new_version" = "$current" ]; then
    echo "$pkg: already at $current"
    return 0
  fi
  echo "$pkg: $current -> $new_version"
  if [ "$check_only" = 1 ]; then
    return 0
  fi
  tag="$tag_prefix$new_version"

  # Prefetch every asset first; touch sources.json only if all succeed.
  local keys key name url hash_args hash
  keys=$(jq -r --arg p "$pkg" '.[$p].assets | keys[]' "$SOURCES")
  local tmp_json
  tmp_json=$(mktemp)
  cp "$SOURCES" "$tmp_json"
  for key in $keys; do
    name=$(jq -r --arg p "$pkg" --arg k "$key" '.[$p].assets[$k].name // ""' "$SOURCES")
    url=$(expand_url "$template" "$repo" "$tag" "$new_version" "$name")
    hash_args=(nix store prefetch-file --json)
    if [ "$fetcher" = "fetchzip" ]; then
      hash_args+=(--unpack)
    fi
    echo "$pkg: prefetch $key ($url)"
    if ! hash=$("${hash_args[@]}" "$url" | jq -r .hash); then
      echo "$pkg: prefetch failed for $key; sources.json unchanged" >&2
      rm -f "$tmp_json"
      return 1
    fi
    jq --arg p "$pkg" --arg k "$key" --arg h "$hash" \
      '.[$p].assets[$k].hash = $h' "$tmp_json" >"$tmp_json.new"
    mv "$tmp_json.new" "$tmp_json"
  done
  jq --arg p "$pkg" --arg v "$new_version" '.[$p].version = $v' \
    "$tmp_json" >"$tmp_json.new"
  mv "$tmp_json.new" "$tmp_json"

  local backup
  backup=$(mktemp)
  cp "$SOURCES" "$backup"
  mv "$tmp_json" "$SOURCES"

  if nix build ".#$pkg" --no-link; then
    echo "$pkg: updated to $new_version and build verified"
    rm -f "$backup"
  else
    echo "$pkg: build failed; sources.json restored" >&2
    mv "$backup" "$SOURCES"
    return 1
  fi
}

if [ "$target" = "--all" ]; then
  status=0
  for pkg in $(jq -r 'keys[]' "$SOURCES"); do
    update_one "$pkg" "" || status=1
  done
  exit "$status"
fi

jq -e --arg p "$target" 'has($p)' "$SOURCES" >/dev/null || {
  echo "error: unknown package '$target' (keys: $(jq -r 'keys | join(", ")' "$SOURCES"))" >&2
  exit 1
}
update_one "$target" "$version_arg"
