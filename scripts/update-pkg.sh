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
# reports whether an update is available. A package marked
# excludeFromAll is updated only when named explicitly; --check
# --all still reports it.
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
  # $1=urlTemplate $2=repo $3=tag $4=version $5=name $6=rev
  local url="$1"
  url="${url//\{repo\}/$2}"
  url="${url//\{tag\}/$3}"
  url="${url//\{version\}/$4}"
  url="${url//\{name\}/$5}"
  url="${url//\{rev\}/$6}"
  printf '%s' "$url"
}

# GitHub API request, authenticated when a token is available.
github_api() {
  local auth=()
  if [ -n "${GITHUB_TOKEN:-}" ]; then
    auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
  fi
  curl -fsSL "${auth[@]}" "https://api.github.com/$1"
}

# Rewrite a JSON file through jq, replacing it only when jq succeeds.
rewrite_json() {
  local file="$1"
  shift
  jq "$@" "$file" >"$file.new" && mv "$file.new" "$file"
}

# State of the update in progress: a rewritten sources.json awaiting
# its build verification, the copy to restore, and scratch files.
pending_tmp=""
pending_backup=""

cleanup_update() {
  if [ -n "$pending_backup" ] && [ -f "$pending_backup" ]; then
    mv "$pending_backup" "$SOURCES"
  fi
  if [ -n "$pending_tmp" ]; then
    rm -f "$pending_tmp" "$pending_tmp.new"
  fi
  pending_tmp=""
  pending_backup=""
}

update_one() {
  # Restore sources.json on any exit that leaves an update unverified,
  # including an interrupt during the build. Installed here rather
  # than at the top because a subshell does not run the parent's EXIT
  # trap, and --all runs each package in one.
  trap cleanup_update EXIT
  trap 'exit 130' INT
  trap 'exit 143' TERM
  local pkg="$1" want_version="$2"
  local repo tag_prefix fetcher current template new_version tag
  repo=$(jq -r --arg p "$pkg" '.[$p].repo' "$SOURCES")
  tag_prefix=$(jq -r --arg p "$pkg" '.[$p].tagPrefix // ""' "$SOURCES")
  fetcher=$(jq -r --arg p "$pkg" '.[$p].fetcher // ""' "$SOURCES")
  current=$(jq -r --arg p "$pkg" '.[$p].version' "$SOURCES")
  template=$(jq -r --arg p "$pkg" '.[$p].urlTemplate // ""' "$SOURCES")

  if [ -n "$want_version" ]; then
    new_version="$want_version"
  else
    local tag_name pattern
    pattern=$(jq -r --arg p "$pkg" '.[$p].releaseTagPattern // ""' "$SOURCES")
    if [ -n "$pattern" ]; then
      # The newest release whose tag matches, for repositories whose
      # latest release is a different kind of tag than the pinned one.
      # Drafts are skipped and the version after the prefix is compared
      # numerically, so the order the API returns does not decide.
      tag_name=$(github_api "repos/$repo/releases?per_page=100" \
        | jq -r --arg re "$pattern" --arg prefix "$tag_prefix" '
            [.[] | select((.draft | not) and (.tag_name | test($re))) | .tag_name]
            | if length == 0 then ""
              else max_by((ltrimstr($prefix) | tonumber?) // 0)
              end')
      if [ -z "$tag_name" ]; then
        echo "$pkg: no release tag matches '$pattern'" >&2
        return 1
      fi
    else
      tag_name=$(github_api "repos/$repo/releases/latest" | jq -r .tag_name)
    fi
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
  # A resolved version never moves a pin backwards. An explicitly
  # named version may, and versions that are not plain numbers keep
  # the release order.
  if [ -z "$want_version" ] \
    && [[ "$new_version" =~ ^[0-9]+$ ]] && [[ "$current" =~ ^[0-9]+$ ]] \
    && [ "$new_version" -lt "$current" ]; then
    echo "$pkg: already at $current (newest matching release is $new_version)"
    return 0
  fi
  echo "$pkg: $current -> $new_version"
  if [ "$check_only" = 1 ]; then
    return 0
  fi
  tag="$tag_prefix$new_version"

  # A package that records a revision gets it resolved from the
  # tag. The commits endpoint answers with the commit for both
  # lightweight and annotated tags.
  local rev=""
  if jq -e --arg p "$pkg" '.[$p] | has("rev")' "$SOURCES" >/dev/null; then
    rev=$(github_api "repos/$repo/commits/$tag" | jq -r '.sha')
    if [ -z "$rev" ] || [ "$rev" = "null" ]; then
      echo "$pkg: could not resolve $tag to a commit; sources.json unchanged" >&2
      return 1
    fi
  fi

  # Prefetch every asset first; touch sources.json only if all succeed.
  local keys key name url hash_args hash
  keys=$(jq -r --arg p "$pkg" '.[$p].assets | keys[]' "$SOURCES")
  local tmp_json
  tmp_json=$(mktemp)
  pending_tmp="$tmp_json"
  cp "$SOURCES" "$tmp_json"
  for key in $keys; do
    name=$(jq -r --arg p "$pkg" --arg k "$key" '.[$p].assets[$k].name // ""' "$SOURCES")
    # An asset may override the package's URL template and fetcher.
    local asset_template asset_fetcher
    asset_template=$(jq -r --arg p "$pkg" --arg k "$key" '.[$p].assets[$k].urlTemplate // ""' "$SOURCES")
    asset_fetcher=$(jq -r --arg p "$pkg" --arg k "$key" '.[$p].assets[$k].fetcher // ""' "$SOURCES")
    url=$(expand_url "${asset_template:-$template}" "$repo" "$tag" "$new_version" "$name" "$rev")
    hash_args=(nix store prefetch-file --json)
    if [ "${asset_fetcher:-$fetcher}" = "fetchzip" ]; then
      hash_args+=(--unpack)
    fi
    echo "$pkg: prefetch $key ($url)"
    if ! hash=$("${hash_args[@]}" "$url" | jq -r .hash) \
      || [ -z "$hash" ] || [ "$hash" = "null" ]; then
      echo "$pkg: prefetch failed for $key; sources.json unchanged" >&2
      return 1
    fi
    rewrite_json "$tmp_json" --arg p "$pkg" --arg k "$key" --arg h "$hash" \
      '.[$p].assets[$k].hash = $h'
  done
  rewrite_json "$tmp_json" --arg p "$pkg" --arg v "$new_version" --arg r "$rev" \
    '.[$p].version = $v | if $r == "" then . else .[$p].rev = $r end'

  local backup
  backup=$(mktemp)
  cp "$SOURCES" "$backup"
  pending_backup="$backup"
  mv "$tmp_json" "$SOURCES"
  pending_tmp=""

  # Packages that produce several flake outputs list them all, so an
  # update is only kept when every one of them still builds.
  local targets=()
  local t
  for t in $(jq -r --arg p "$pkg" '.[$p].buildTargets // [$p] | .[]' "$SOURCES"); do
    targets+=(".#$t")
  done
  if nix build "${targets[@]}" --no-link; then
    echo "$pkg: updated to $new_version and build verified"
    rm -f "$backup"
    pending_backup=""
  else
    echo "$pkg: build failed; sources.json restored" >&2
    cleanup_update
    return 1
  fi
}

if [ "$target" = "--all" ]; then
  status=0
  # Checking costs one API request, so it covers every package;
  # updating skips the ones marked excludeFromAll.
  if [ "$check_only" = 1 ]; then
    packages=$(jq -r 'keys[]' "$SOURCES")
  else
    packages=$(jq -r 'keys[] as $k | select(.[$k].excludeFromAll != true) | $k' "$SOURCES")
  fi
  for pkg in $packages; do
    # A function on the left of || runs with errexit disabled all the
    # way down, so each package gets a subshell of its own and the
    # status is read afterwards.
    set +e
    ( set -e; update_one "$pkg" "" )
    rc=$?
    set -e
    case "$rc" in
      0) ;;
      130 | 143) exit "$rc" ;;
      *) status=1 ;;
    esac
  done
  exit "$status"
fi

jq -e --arg p "$target" 'has($p)' "$SOURCES" >/dev/null || {
  echo "error: unknown package '$target' (keys: $(jq -r 'keys | join(", ")' "$SOURCES"))" >&2
  exit 1
}
update_one "$target" "$version_arg"
