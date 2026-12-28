#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

RULES="$TMP/mgk.bzl"
MANAGER="$TMP/KernelSU-Next/kernel"
mkdir -p "$MANAGER"
cp "$ROOT/kernel/build/bazel_mgk_rules/mgk.bzl" "$RULES"

python3 "$ROOT/scripts/inject_kleaf_manager.py" \
    "$RULES" "$MANAGER" 30123 123 v1.2.3 v1.2.3 "" "" "" ""
[[ "$(grep -Fc "KSU_SRC=$MANAGER" "$RULES")" == 2 ]]
[[ "$(grep -Fc '"KSU_GIT_VERSION=123"' "$RULES")" == 2 ]]
[[ "$(grep -Fc 'content.append("BRANCH=majesty")' "$RULES")" == 1 ]]

python3 "$ROOT/scripts/inject_kleaf_manager.py" \
    "$RULES" "$MANAGER" 30123 123 v1.2.3 v1.2.3 "" "" "" ""
[[ "$(grep -Fc "KSU_SRC=$MANAGER" "$RULES")" == 2 ]]
[[ "$(grep -Fc '"KSU_GIT_VERSION=123"' "$RULES")" == 2 ]]
[[ "$(grep -Fc 'content.append("BRANCH=majesty")' "$RULES")" == 1 ]]

echo "KLEAF manager build arguments are injected into both kernel targets."
