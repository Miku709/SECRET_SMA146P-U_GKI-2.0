#!/usr/bin/env bash
set -euo pipefail

PREVIOUS_TAG="${1:-}"
TARGET="${2:-HEAD}"

git rev-parse --verify "${TARGET}^{commit}" >/dev/null

if [[ -n "$PREVIOUS_TAG" ]]; then
    git rev-parse --verify "${PREVIOUS_TAG}^{commit}" >/dev/null
    RANGE="${PREVIOUS_TAG}..${TARGET}"
else
    RANGE="$TARGET"
fi

COMMITS="$(git log --no-merges --format='%h%x09%s' "$RANGE")"

echo "## Changes"
echo
if [[ -z "$COMMITS" ]]; then
    echo "No commits since the previous release."
else
    while IFS=$'\t' read -r hash subject; do
        printf -- '- %s (`%s`)\n' "$subject" "$hash"
    done <<< "$COMMITS"
fi
