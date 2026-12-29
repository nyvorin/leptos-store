#!/usr/bin/env bash
# Decide whether the commits since the last release warrant a new crate version.
#
# A release is warranted when a file that ships in the crate has changed since
# the last release tag. What ships is the `include` list in Cargo.toml, read
# here as globs anchored at the repository root.
#
# A manual run of the release workflow (GITHUB_EVENT_NAME=workflow_dispatch)
# is an explicit request and always releases. So does a history with no
# release tag.
#
# Output (stdout, key=value, one per line):
#   should_release=true|false
#   reason=<one line>
# The changed shipped files, if any, are listed on stderr.
#
# Usage: ./scripts/should-release.sh [base-ref] [head-ref]
#   base-ref  ref to compare against (default: latest v* tag reachable from head)
#   head-ref  ref being released     (default: HEAD)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

cd "$PROJECT_ROOT"

# Print the Cargo.toml `include` entries as git pathspecs, one per line.
shipped_pathspecs() {
    awk '/^include[[:space:]]*=/ { on = 1 } on { print } on && /\]/ { exit }' Cargo.toml \
        | grep -oE '"[^"]+"' \
        | tr -d '"' \
        | sed 's|^|:(glob)|'
}

# Print the latest v* tag reachable from the given ref, or nothing.
last_release_tag() {
    git describe --tags --match 'v*' --abbrev=0 "$1" 2>/dev/null || true
}

# Print the shipped files that differ between two refs.
changed_shipped_files() {
    local base="$1" head="$2" spec
    local specs=()

    while IFS= read -r spec; do
        specs+=("$spec")
    done < <(shipped_pathspecs)

    if [ "${#specs[@]}" -eq 0 ]; then
        echo "Error: no include list found in Cargo.toml" >&2
        return 1
    fi

    git diff --name-only "${base}..${head}" -- "${specs[@]}"
}

emit() {
    echo "should_release=$1"
    echo "reason=$2"
}

main() {
    local base="${1:-}" head="${2:-HEAD}" changed count

    if [ "${GITHUB_EVENT_NAME:-}" = "workflow_dispatch" ]; then
        emit true "manual run"
        return
    fi

    if [ -z "$base" ]; then
        base="$(last_release_tag "$head")"
    fi
    if [ -z "$base" ]; then
        emit true "no release tag found"
        return
    fi

    changed="$(changed_shipped_files "$base" "$head")"
    if [ -z "$changed" ]; then
        emit false "nothing that ships in the crate changed since $base"
        return
    fi

    count="$(echo "$changed" | wc -l | tr -d ' ')"
    echo "Shipped files changed since $base:" >&2
    echo "$changed" >&2
    emit true "$count shipped file(s) changed since $base"
}

main "$@"
