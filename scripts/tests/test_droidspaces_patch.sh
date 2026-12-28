#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SOURCE="$ROOT/kernel-6.6/include/linux/sched.h"
PATCH="$ROOT/scripts/patches/droidspaces-fix-sysvipc-kabi.patch"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/include/linux"
cp "$SOURCE" "$TMP/include/linux/sched.h"
git -C "$TMP" apply --unidiff-zero --check "$PATCH"
git -C "$TMP" apply --unidiff-zero "$PATCH"
grep -Fq 'ANDROID_KABI_USE(6, struct sysv_sem sysvsem);' "$TMP/include/linux/sched.h"
grep -Fq \
    '_ANDROID_KABI_REPLACE(ANDROID_KABI_RESERVE(7); ANDROID_KABI_RESERVE(8), struct sysv_shm sysvshm);' \
    "$TMP/include/linux/sched.h"
grep -Fq '// struct sysv_sem' "$TMP/include/linux/sched.h"
grep -Fq '// struct sysv_shm' "$TMP/include/linux/sched.h"

echo "DroidSpaces SYSVIPC KABI patch applies and verifies."
