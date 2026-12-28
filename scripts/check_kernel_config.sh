#!/usr/bin/env bash
set -euo pipefail

CONFIG_FILE="${1:?Usage: $0 <resolved-config> <root-flavor> <droidspaces-enabled>}"
ROOT_FLAVOR="${2:?Missing root flavor}"
DROIDSPACES="${3:?Missing DroidSpaces selection}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KERNEL_DIR="${KERNEL_DIR:-$ROOT/kernel-6.6}"

[[ -s "$CONFIG_FILE" ]] || {
    echo "ERROR: Resolved kernel config is missing: $CONFIG_FILE" >&2
    exit 1
}
[[ "$DROIDSPACES" == true || "$DROIDSPACES" == false ]] || {
    echo "ERROR: DroidSpaces selection must be true or false" >&2
    exit 1
}

check_config() {
    local symbol="$1" expected="$2" actual
    actual="$("$KERNEL_DIR/scripts/config" --file "$CONFIG_FILE" --state "$symbol")"
    if [[ "$actual" != "$expected" ]]; then
        printf 'ERROR: CONFIG_%s expected %s, got %s\n' \
            "$symbol" "$expected" "${actual:-undefined}" >&2
        return 1
    fi
    printf 'CONFIG_%s=%s\n' "$symbol" "$actual"
}

check_disabled() {
    local symbol="$1" actual
    actual="$("$KERNEL_DIR/scripts/config" --file "$CONFIG_FILE" --state "$symbol")"
    if [[ "$actual" != n && "$actual" != undef ]]; then
        printf 'ERROR: CONFIG_%s must be disabled, got %s\n' "$symbol" "$actual" >&2
        return 1
    fi
    printf 'CONFIG_%s=%s (disabled)\n' "$symbol" "$actual"
}

echo "Resolved kernel configuration: $CONFIG_FILE"
echo "Device: Samsung Galaxy A14 5G SM-A146P (a14xm / MT6833)"
echo "Root flavor: $ROOT_FLAVOR"
echo "DroidSpaces: $DROIDSPACES"

for setting in \
    SECURITY_SELINUX:y DM_VERITY:y WT_SECURITY_MODULE:m WT_SECUREBOOT_FUSE:m \
    SECURITY_DEFEX:n MODVERSIONS:y KPROBES:y OVERLAY_FS:y \
    TMPFS_XATTR:y TMPFS_POSIX_ACL:y ZRAM:y ZSMALLOC:y ZRAM_WRITEBACK:y; do
    check_config "${setting%:*}" "${setting#*:}"
done
check_disabled SECURITY_DEFEX_USER
check_disabled KSU_SUSFS
check_disabled SUSFS
check_disabled NOMOUNT

case "$ROOT_FLAVOR" in
    next)
        check_config KSU y
        check_config KPROBE_EVENTS y
        check_config EXT4_FS y
        ;;
    finasu)
        check_config KSU y
        check_config KPROBE_EVENTS y
        check_config KALLSYMS_ALL y
        check_config EXT4_FS y
        check_config HEADERS_INSTALL y
        ;;
    sukisu)
        check_config KSU y
        check_config KPROBES y
        check_config EXT4_FS y
        ;;
    kazesu)
        check_config KSU y
        check_config KPM y
        check_config KPROBES y
        check_config KPROBE_EVENTS y
        check_config KALLSYMS y
        check_config KALLSYMS_ALL y
        check_config EXT4_FS y
        check_config MODULES y
        check_config MODULE_UNLOAD y
        ;;
    bakasu)
        check_config KSU y
        check_config KALLSYMS_ALL y
        check_config KPROBES y
        check_config EXT4_FS y
        check_config KSU_TRACEPOINT_HOOK n
        ;;
    *)
        echo "ERROR: Unknown root flavor: $ROOT_FLAVOR" >&2
        exit 1
        ;;
esac

if [[ "$DROIDSPACES" == true ]]; then
    while IFS= read -r line; do
        [[ "$line" == CONFIG_*=* ]] || continue
        setting="${line#CONFIG_}"
        check_config "${setting%%=*}" "${setting#*=}"
    done < "$ROOT/scripts/configs/droidspaces.config"
else
    echo "DroidSpaces configuration not requested; its compatibility patch was not applied."
fi

echo "All configuration checks passed for $ROOT_FLAVOR."
