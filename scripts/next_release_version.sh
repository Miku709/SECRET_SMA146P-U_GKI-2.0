#!/usr/bin/env bash
set -euo pipefail

usage() {
    echo "Usage: $0 [--latest]" >&2
    exit 2
}

[[ $# -le 1 ]] || usage
if [[ $# -eq 1 && "$1" != "--latest" ]]; then
    usage
fi

mapfile -t VERSION_TAGS < <(
    git tag --list |
        grep -E '^v?(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$' |
        sort -V
)

LATEST=""
if (( ${#VERSION_TAGS[@]} > 0 )); then
    LATEST="${VERSION_TAGS[${#VERSION_TAGS[@]} - 1]}"
fi

if [[ "${1:-}" == "--latest" ]]; then
    printf '%s\n' "$LATEST"
    exit 0
fi

if [[ -z "$LATEST" ]]; then
    echo "v1.0.0"
    exit 0
fi

VERSION="${LATEST#v}"
IFS='.' read -r MAJOR MINOR PATCH <<< "$VERSION"
RELEASE_NOTES="$(git log "${LATEST}..HEAD" --format=%B)"

if grep -Eiq '(^|[[:space:]])BREAKING[ -]CHANGE:|^[[:alnum:]_-]+(\([^)]*\))?!:' <<< "$RELEASE_NOTES"; then
    ((MAJOR += 1))
    MINOR=0
    PATCH=0
elif grep -Eiq '^feat(\([^)]*\))?:' <<< "$RELEASE_NOTES"; then
    ((MINOR += 1))
    PATCH=0
else
    ((PATCH += 1))
fi

printf 'v%s.%s.%s\n' "$MAJOR" "$MINOR" "$PATCH"
