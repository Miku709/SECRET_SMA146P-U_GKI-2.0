#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

merge_fragments() {
    awk '
        /^(CONFIG_[A-Za-z0-9_]+=|# CONFIG_[A-Za-z0-9_]+ is not set)/ {
            symbol = $0
            sub(/^# /, "", symbol)
            sub(/=.*/, "", symbol)
            sub(/ is not set$/, "", symbol)
            setting[symbol] = $0
        }
        END {
            for (symbol in setting) print setting[symbol]
        }
    ' "$@"
}

for flavor in next finasu sukisu kazesu bakasu; do
    merge_fragments "$ROOT/scripts/configs/common.config" \
        "$ROOT/scripts/configs/$flavor.config" \
        "$ROOT/scripts/configs/droidspaces.config" > "$TMP/kernel.config"
    KERNEL_DIR="$ROOT/kernel-6.6" \
        bash "$ROOT/scripts/check_kernel_config.sh" "$TMP/kernel.config" "$flavor" true \
        > /dev/null
done

merge_fragments "$ROOT/scripts/configs/common.config" \
    "$ROOT/scripts/configs/next.config" > "$TMP/kernel.config"
KERNEL_DIR="$ROOT/kernel-6.6" \
    bash "$ROOT/scripts/check_kernel_config.sh" "$TMP/kernel.config" next false \
    > /dev/null

for setting in CONFIG_NOMOUNT=y CONFIG_KSU_SUSFS=y; do
    merge_fragments "$ROOT/scripts/configs/common.config" \
        "$ROOT/scripts/configs/next.config" \
        "$ROOT/scripts/configs/droidspaces.config" > "$TMP/kernel.config"
    printf '%s\n' "$setting" >> "$TMP/kernel.config"
    if KERNEL_DIR="$ROOT/kernel-6.6" \
        bash "$ROOT/scripts/check_kernel_config.sh" "$TMP/kernel.config" next true \
        > /dev/null 2>&1; then
        echo "Config audit accepted forbidden setting: $setting" >&2
        exit 1
    fi
    sed -i "\|^$setting\$|d" "$TMP/kernel.config"
done

echo "Resolved-config audit accepts requested settings and rejects SUSFS/NoMount."
