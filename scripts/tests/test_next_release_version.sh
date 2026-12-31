#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$ROOT/scripts/next_release_version.sh"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

git -C "$TMP_DIR" init --quiet
git -C "$TMP_DIR" config user.name "Version test"
git -C "$TMP_DIR" config user.email "version-test@example.invalid"
git -C "$TMP_DIR" config commit.gpgsign false

commit() {
    printf '%s\n' "$1" >> "$TMP_DIR/commits.txt"
    git -C "$TMP_DIR" add commits.txt
    git -C "$TMP_DIR" commit --quiet \
        -m "$1" \
        -m "Co-authored-by: copilot-swe-agent[bot] <198982749+Copilot@users.noreply.github.com>"
}

expect_version() {
    local expected="$1"
    local actual
    actual="$(cd "$TMP_DIR" && bash "$SCRIPT")"
    [[ "$actual" == "$expected" ]] || {
        echo "Expected $expected, got $actual" >&2
        exit 1
    }
}

commit "initial"
expect_version "v1.0.0"
[[ "$(cd "$TMP_DIR" && bash "$SCRIPT" --latest)" == "" ]]

git -C "$TMP_DIR" tag v1.0.0
commit "fix: correct behavior"
expect_version "v1.0.1"
notes="$(cd "$TMP_DIR" && bash "$ROOT/scripts/generate_release_notes.sh" v1.0.0)"
grep -q 'fix: correct behavior' <<< "$notes"
! grep -q 'initial' <<< "$notes"

git -C "$TMP_DIR" tag v1.0.1
commit "feat: add capability"
expect_version "v1.1.0"

git -C "$TMP_DIR" tag v1.1.0
commit "feat!: replace public interface"
expect_version "v2.0.0"

git -C "$TMP_DIR" tag v2.0.0
commit "chore: maintenance"
commit "document compatibility"
expect_version "v2.0.1"

echo "Semantic release version tests passed."
