#!/usr/bin/env bash
# Update a custom package (pkgs/sources.json) to a new upstream
# GitHub release: resolve the version, prefetch every asset, rewrite
# version + hashes in sources.json, and verify with nix build.
#
# Usage:
#   scripts/update-pkg.sh [--check] <pkg> [version|revision]
#   scripts/update-pkg.sh [--check] --all
#
# <pkg> is a key of pkgs/sources.json. Without an
# explicit version, the latest GitHub release is used. --check only
# reports whether an update is available. A package marked
# excludeFromAll is updated only when named explicitly; --check
# --all still reports it. A package with a branch instead of
# releases is pinned to the newest commit on that branch whose
# requiredWorkflows all succeeded; its explicit argument is a
# revision, and its version is 0-unstable-<commit date>. A branch
# pin newer than that commit, or not an ancestor of it, is kept:
# only an explicitly named revision moves it. An asset with fetcher
# fixedOutput names a passthru fixed-output derivation
# of the package output, whose hash is refreshed by building it
# after the source pin moves.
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

# GitHub API request, authenticated when a token is available. The
# HTTP status is checked here and failures say which kind they are,
# so a rate limit or a renamed workflow never reads as an empty
# result. Callers still check the return status: a function on the
# left of || or in a condition runs with errexit disabled.
github_api() {
  local auth=() body status message
  if [ -n "${GITHUB_TOKEN:-}" ]; then
    auth=(-H "Authorization: Bearer $GITHUB_TOKEN")
  fi
  body=$(mktemp) || return 1
  if ! status=$(curl -sSL --connect-timeout 15 --max-time 60 -o "$body" -w '%{http_code}' "${auth[@]}" "https://api.github.com/$1"); then
    rm -f "$body"
    echo "error: GitHub API request got no HTTP response (network failure?): $1" >&2
    return 1
  fi
  if [ "$status" != "200" ]; then
    message=$(jq -r '.message // empty' "$body" 2>/dev/null) || message=""
    rm -f "$body"
    case "$status" in
      403 | 429)
        echo "error: GitHub API rate limit or access refusal (HTTP $status): $1${message:+: $message}" >&2
        ;;
      404)
        echo "error: GitHub API not found (HTTP 404): $1${message:+: $message} (a repository, branch, workflow or revision may have been renamed or removed)" >&2
        ;;
      *)
        echo "error: GitHub API HTTP $status: $1${message:+: $message}" >&2
        ;;
    esac
    return 1
  fi
  cat "$body"
  rm -f "$body"
}

# Rewrite a JSON file through jq, replacing it only when jq succeeds
# and leaving no temporary file behind when it does not.
rewrite_json() {
  local file="$1"
  shift
  if ! jq "$@" "$file" >"$file.new"; then
    rm -f "$file.new"
    return 1
  fi
  mv "$file.new" "$file"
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
  # An interrupt can land inside rewrite_json itself.
  rm -f "$SOURCES.new"
  pending_tmp=""
  pending_backup=""
}

# Newest branch commit whose required workflows all succeeded, or
# the explicitly named revision. Prints "pin <rev> <version>", or
# "keep <rev> <version> <reason>" when the current pin is not an
# ancestor of that commit and an automatic update must not move it.
# The version is 0-unstable-<UTC commit date>. Every request is
# checked explicitly: this function runs on the left of ||, where
# bash disables errexit, and a failed request must not read as an
# empty result.
resolve_branch_pin() {
  local pkg="$1" repo="$2" branch="$3" want="$4"
  local response parsed rev="" date=""
  if [ -n "$want" ]; then
    response=$(github_api "repos/$repo/commits/$want") || return 1
    parsed=$(jq -r '"\(.sha) \(.commit.committer.date)"' <<<"$response") || return 1
    read -r rev date <<<"$parsed"
    if [ -z "$rev" ] || [ "$rev" = "null" ]; then
      echo "$pkg: could not resolve revision '$want'" >&2
      return 1
    fi
    printf 'pin %s 0-unstable-%s\n' "$rev" "${date%%T*}"
    return 0
  fi

  local current_rev current_version
  current_rev=$(jq -r --arg p "$pkg" '.[$p].rev // ""' "$SOURCES") || return 1
  current_version=$(jq -r --arg p "$pkg" '.[$p].version' "$SOURCES") || return 1

  # Head commits of successful runs, intersected across workflows:
  # one request per required workflow.
  local workflows common="" first=1 wf shas sha kept
  workflows=$(jq -r --arg p "$pkg" '.[$p].requiredWorkflows[]?' "$SOURCES") || return 1
  if [ -z "$workflows" ]; then
    echo "$pkg: branch package has no requiredWorkflows" >&2
    return 1
  fi
  for wf in $workflows; do
    response=$(github_api "repos/$repo/actions/workflows/$wf/runs?branch=$branch&status=success&per_page=100") || return 1
    shas=$(jq -r '.workflow_runs[].head_sha' <<<"$response") || return 1
    if [ "$first" = 1 ]; then
      common="$shas"
      first=0
      continue
    fi
    kept=""
    for sha in $common; do
      case $'\n'"$shas"$'\n' in
        *$'\n'"$sha"$'\n'*) kept+="$sha"$'\n' ;;
      esac
    done
    common="$kept"
  done

  # Run order is not commit order (reruns, delayed jobs), so the
  # newest green commit is picked by walking the branch itself. The
  # walk is by committer date, not ancestry, so it decides nothing
  # about the current pin beyond whether the pin is in the window.
  response=$(github_api "repos/$repo/commits?sha=$branch&per_page=100") || return 1
  local commits commit_date green_rev="" green_date=""
  local current_seen=0
  commits=$(jq -r '.[] | "\(.sha) \(.commit.committer.date)"' <<<"$response") || return 1
  while read -r sha commit_date; do
    [ -n "$sha" ] || continue
    if [ -n "$current_rev" ] && [ "$sha" = "$current_rev" ]; then
      current_seen=1
    fi
    if [ -z "$green_rev" ]; then
      case $'\n'"$common"$'\n' in
        *$'\n'"$sha"$'\n'*)
          green_rev="$sha"
          green_date="$commit_date"
          ;;
      esac
    fi
  done <<<"$commits"

  if [ -z "$green_rev" ]; then
    # A pin inside the window is kept while CI is broken; a pin the
    # window no longer reaches is an error, since nothing here can
    # tell a long CI outage from a pin that left the branch.
    if [ "$current_seen" = 1 ]; then
      printf 'keep %s %s among the last 100 %s commits, none of which is green; name a revision explicitly to move it\n' \
        "$current_rev" "$current_version" "$branch"
      return 0
    fi
    echo "$pkg: no commit in the last 100 on $branch has all required workflows green (the API answered; CI is red, cancelled or still running)" >&2
    return 1
  fi
  if [ -n "$current_rev" ] && [ "$current_rev" != "$green_rev" ]; then
    # Only a pin the green commit descends from is moved. Ancestry
    # comes from one comparison request, never from commit dates or
    # walk order: a merge can put a parallel branch's green commit
    # ahead of the pin by date without containing it.
    response=$(github_api "repos/$repo/compare/$current_rev...$green_rev") || return 1
    local comparison
    comparison=$(jq -r '.status' <<<"$response") || return 1
    case "$comparison" in
      ahead | identical) ;;
      behind)
        printf 'keep %s %s newer than the newest green %s commit (%s); name a revision explicitly to move it\n' \
          "$current_rev" "$current_version" "$branch" "$green_rev"
        return 0
        ;;
      diverged)
        printf 'keep %s %s not an ancestor of the newest green %s commit (%s); name a revision explicitly to move it\n' \
          "$current_rev" "$current_version" "$branch" "$green_rev"
        return 0
        ;;
      *)
        echo "$pkg: unexpected comparison status '$comparison'" >&2
        return 1
        ;;
    esac
  fi
  printf 'pin %s 0-unstable-%s\n' "$green_rev" "${green_date%%T*}"
}

# Refresh fixed-output asset hashes in the installed sources.json.
# The old hash must go first: a fixed-output derivation whose output
# is already in the store is not rebuilt, however far its inputs
# moved, so building with a placeholder hash is what makes Nix
# fetch again and report the hash it got.
refresh_fixed_output() {
  local pkg="$1"
  local placeholder="sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
  local key keys passthru output hash
  keys=$(jq -r --arg p "$pkg" \
    '.[$p].assets | to_entries[] | select(.value.fetcher == "fixedOutput") | .key' \
    "$SOURCES") || return 1
  for key in $keys; do
    passthru=$(jq -r --arg p "$pkg" --arg k "$key" '.[$p].assets[$k].passthru' "$SOURCES") || return 1
    rewrite_json "$SOURCES" --arg p "$pkg" --arg k "$key" --arg h "$placeholder" \
      '.[$p].assets[$k].hash = $h' || return 1
    echo "$pkg: refresh $key (nix build .#$pkg.passthru.$passthru)"
    if output=$(nix build ".#$pkg.passthru.$passthru" --no-link 2>&1); then
      echo "$pkg: $key built with a placeholder hash; sources.json restored" >&2
      return 1
    fi
    hash=$(printf '%s\n' "$output" \
      | sed -n 's/^[[:space:]]*got:[[:space:]]*//p' | head -n 1)
    if [ -z "$hash" ]; then
      printf '%s\n' "$output" >&2
      echo "$pkg: $key failed without a hash mismatch; sources.json restored" >&2
      return 1
    fi
    rewrite_json "$SOURCES" --arg p "$pkg" --arg k "$key" --arg h "$hash" \
      '.[$p].assets[$k].hash = $h' || return 1
    echo "$pkg: $key $hash"
  done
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

  local branch current_rev resolved_rev=""
  branch=$(jq -r --arg p "$pkg" '.[$p].branch // ""' "$SOURCES")
  current_rev=$(jq -r --arg p "$pkg" '.[$p].rev // ""' "$SOURCES")

  if [ -n "$branch" ]; then
    # The revision is the pin; the version only names its date, so
    # a same-day commit is still an update and an unchanged
    # revision never is.
    local pin pin_state pin_reason
    pin=$(resolve_branch_pin "$pkg" "$repo" "$branch" "$want_version") || return 1
    read -r pin_state resolved_rev new_version pin_reason <<<"$pin"
    if [ "$pin_state" = "keep" ]; then
      echo "$pkg: keeping $current ($current_rev): $pin_reason"
      return 0
    fi
    if [ "$resolved_rev" = "$current_rev" ]; then
      echo "$pkg: already at $current ($current_rev)"
      return 0
    fi
  elif [ -n "$want_version" ]; then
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
              end') || return 1
      if [ -z "$tag_name" ]; then
        echo "$pkg: no release tag matches '$pattern'" >&2
        return 1
      fi
    else
      tag_name=$(github_api "repos/$repo/releases/latest" | jq -r .tag_name) || return 1
    fi
    if [ -z "$tag_name" ] || [ "$tag_name" = "null" ]; then
      echo "$pkg: latest release has no tag name" >&2
      return 1
    fi
    case "$tag_name" in
      "$tag_prefix"*) ;;
      *) echo "$pkg: unexpected tag '$tag_name' (prefix '$tag_prefix' expected)" >&2; return 1 ;;
    esac
    new_version="${tag_name#"$tag_prefix"}"
  fi

  if [ -z "$branch" ] && [ "$new_version" = "$current" ]; then
    echo "$pkg: already at $current"
    return 0
  fi
  # A resolved version never moves a pin backwards. An explicitly
  # named version may, and versions that are not plain numbers keep
  # the release order.
  if [ -z "$branch" ] && [ -z "$want_version" ] \
    && [[ "$new_version" =~ ^[0-9]+$ ]] && [[ "$current" =~ ^[0-9]+$ ]] \
    && [ "$new_version" -lt "$current" ]; then
    echo "$pkg: already at $current (newest matching release is $new_version)"
    return 0
  fi
  if [ -n "$branch" ]; then
    echo "$pkg: $current ($current_rev) -> $new_version ($resolved_rev)"
  else
    echo "$pkg: $current -> $new_version"
  fi
  if [ "$check_only" = 1 ]; then
    return 0
  fi
  tag="$tag_prefix$new_version"

  # A release package that records a revision gets it resolved from
  # the tag; a branch package already carries its revision. The
  # commits endpoint answers with the commit for both lightweight
  # and annotated tags.
  local rev="$resolved_rev"
  if [ -z "$rev" ] && jq -e --arg p "$pkg" '.[$p] | has("rev")' "$SOURCES" >/dev/null; then
    rev=$(github_api "repos/$repo/commits/$tag" | jq -r '.sha') || return 1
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
    # Fixed-output assets are refreshed by building them once the
    # new source pin is installed.
    if [ "$asset_fetcher" = "fixedOutput" ]; then
      continue
    fi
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

  if ! refresh_fixed_output "$pkg"; then
    cleanup_update
    return 1
  fi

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
