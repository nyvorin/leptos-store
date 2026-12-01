#!/usr/bin/env bash
# Sync the leptos-store version shown in docs with Cargo.toml.
#
# Docs reference the crate as MAJOR.MINOR (e.g. leptos-store = "0.11").
# Usage: ./scripts/sync-doc-versions.sh
#
# Run automatically by bump-version.sh and the release workflow. The
# `docs_reference_current_version` test fails if docs drift from Cargo.toml.

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
cd "$PROJECT_ROOT"

VERSION=$("$SCRIPT_DIR/get-version.sh")
IFS='.' read -r MAJOR MINOR _ <<< "$VERSION"
SHORT="$MAJOR.$MINOR"

for file in README.md SKILL.md AUTHORING.md src/lib.rs; do
    [[ -f "$file" ]] || continue
    perl -pi -e "
        s/(leptos-store = \")\d+\.\d+(\")/\${1}$SHORT\${2}/;
        s/(leptos-store = \{ version = \")\d+\.\d+(\")/\${1}$SHORT\${2}/;
        s/^(- leptos-store )\d+\.\d+\$/\${1}$SHORT/;
        s/^(  version: \")\d+\.\d+(\")/\${1}$SHORT\${2}/;
    " "$file"
done

echo "Docs synced to leptos-store $SHORT"
