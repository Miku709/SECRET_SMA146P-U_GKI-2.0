#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/build-kernel.yml"
BUILD="$ROOT/scripts/build_ksu.sh"

[[ -s "$WORKFLOW" && -s "$BUILD" ]]
for flavor in next finasu sukisu kazesu bakasu; do
    [[ -s "$ROOT/scripts/configs/$flavor.config" ]]
    grep -Fq "$flavor" "$BUILD"
    grep -Fq "$flavor" "$WORKFLOW"
done

grep -Fq "['next','finasu','sukisu','kazesu','bakasu']" "$WORKFLOW" ||
    grep -Fq '["next","finasu","sukisu","kazesu","bakasu"]' "$WORKFLOW"
grep -Fq 'scripts/configs/droidspaces.config' "$BUILD"
grep -Fq 'droidspaces-fix-sysvipc-kabi.patch' "$BUILD"
grep -Fq 'check_kernel_config.sh' "$BUILD"
grep -Fq 'package_kernel.sh' "$BUILD"

for setting in \
    CONFIG_SYSVIPC=y CONFIG_POSIX_MQUEUE=y CONFIG_IPC_NS=y CONFIG_PID_NS=y \
    CONFIG_USER_NS=y CONFIG_DEVTMPFS=y CONFIG_IP_SET=y CONFIG_NETFILTER_XT_SET=y; do
    grep -Fxq "$setting" "$ROOT/scripts/configs/droidspaces.config"
done

if grep -R -n -E 'CONFIG_KSU_SUSFS=y|CONFIG_NOMOUNT=y|prepare_susfs|nomount-setup' \
    "$ROOT/scripts/configs" "$BUILD" "$ROOT/scripts/build_samsung_kleaf.sh"; then
    echo "SUSFS or NoMount integration must remain out of this build stage" >&2
    exit 1
fi

if grep -Eq 'kernel_source:|6\.6\.89|6\.6\.127.*Both|kernel source selection' "$WORKFLOW"; then
    echo "Kernel source version selection is not part of this workflow" >&2
    exit 1
fi

echo "Build workflow inputs and flavor/config coverage are consistent."
