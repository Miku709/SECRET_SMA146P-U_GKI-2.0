#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

new_repo() {
    local name="$1" path="$TMP/$1"
    git init --quiet --bare "$TMP/$name.git"
    git init --quiet -b main "$path"
    git -C "$path" config user.name "Workflow test"
    git -C "$path" config user.email "workflow-test@example.invalid"
    git -C "$path" remote add origin "$TMP/$name.git"
}

commit_and_push() {
    local path="$1" branch="$2" message="$3"
    git -C "$path" add .
    git -C "$path" commit --quiet -m "$message" \
        -m "Co-authored-by: copilot-swe-agent[bot] <198982749+Copilot@users.noreply.github.com>"
    git -C "$path" push --quiet -u origin "$branch"
}

check_value() {
    local info="$1" key="$2" expected="$3"
    grep -Fxq "$key=$expected" <<< "$info" || {
        printf 'Expected %s=%s in manager version output:\n%s\n' "$key" "$expected" "$info" >&2
        exit 1
    }
}

new_repo next
mkdir -p "$TMP/next/manager"
printf 'return major * 30000 + commitCount\n' > "$TMP/next/manager/build.gradle.kts"
commit_and_push "$TMP/next" main "next base"
git -C "$TMP/next" tag -a v1.0.0 -m v1.0.0
git -C "$TMP/next" push --quiet origin --tags
git -C "$TMP/next" checkout --quiet -b dev
printf '\n// dev\n' >> "$TMP/next/manager/build.gradle.kts"
commit_and_push "$TMP/next" dev "next dev"
git -C "$TMP/next" checkout --quiet -b dev-susfs
git -C "$TMP/next" push --quiet -u origin dev-susfs
info="$(bash "$ROOT/scripts/resolve_manager_version.sh" "$TMP/next" next)"
check_value "$info" ROOT_VERSION 30002
check_value "$info" ROOT_GIT_VERSION 2
check_value "$info" ROOT_GIT_TAG v1.0.0

new_repo finasu
mkdir -p "$TMP/finasu/kernel"
printf 'FinaSU kernel source\n' > "$TMP/finasu/kernel/Makefile"
commit_and_push "$TMP/finasu" main "FinaSU release"
git -C "$TMP/finasu" tag -a v1.8.2 -m v1.8.2
git -C "$TMP/finasu" push --quiet origin --tags
git -C "$TMP/finasu" checkout --quiet --detach v1.8.2
info="$(bash "$ROOT/scripts/resolve_manager_version.sh" "$TMP/finasu" finasu)"
check_value "$info" ROOT_VERSION 30001
check_value "$info" ROOT_GIT_VERSION 1
check_value "$info" ROOT_GIT_TAG 1.8.2

new_repo sukisu
git -C "$TMP/sukisu" checkout --quiet -b builtin
mkdir -p "$TMP/sukisu/kernel/kbuild-config"
cat > "$TMP/sukisu/kernel/kbuild-config/version.mk" <<'EOF'
VERSION_BASE := 100000
VERSION_OFFSET := 5
REPO_BRANCH := builtin
KSU_VERSION := $(shell expr $(VERSION_BASE) + $(LOCAL_COUNT) + $(VERSION_OFFSET))
EOF
commit_and_push "$TMP/sukisu" builtin "SukiSU source"
info="$(bash "$ROOT/scripts/resolve_manager_version.sh" "$TMP/sukisu" sukisu)"
check_value "$info" ROOT_VERSION 100006

new_repo kazesu
mkdir -p "$TMP/kazesu/kernel" "$TMP/kazesu/manager"
cat > "$TMP/kazesu/kernel/Kbuild" <<'EOF'
VERSION_BASE := 10000
VERSION_OFFSET := 5
EOF
cat > "$TMP/kazesu/manager/build.gradle.kts" <<'EOF'
val major = 1
val end = 5
return major * 10000 + commitCount + end
EOF
commit_and_push "$TMP/kazesu" main "KazeSU source"
info="$(bash "$ROOT/scripts/resolve_manager_version.sh" "$TMP/kazesu" kazesu)"
check_value "$info" ROOT_VERSION 10006

new_repo bakasu
printf 'BakaSU kernel source\n' > "$TMP/bakasu/README"
commit_and_push "$TMP/bakasu" main "BakaSU source"
info="$(bash "$ROOT/scripts/resolve_manager_version.sh" "$TMP/bakasu" bakasu)"
check_value "$info" ROOT_VERSION 30701

echo "All five root-manager version rules resolve as expected."
