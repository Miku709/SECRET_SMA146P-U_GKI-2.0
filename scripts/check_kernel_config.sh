#!/usr/bin/env bash
set -euo pipefail

CONFIG_FILE="${1:-}"
ROOT_FLAVOR="${2:-}"
SUSFS_ACTIVE="${3:-0}"
NOMOUNT_ENABLED="${4:-false}"

if [[ -z "$CONFIG_FILE" || -z "$ROOT_FLAVOR" ]]; then
    echo "Usage: $0 <kernel-config> <root-flavor> [susfs-enabled] [nomount-enabled]" >&2
    exit 1
fi

if [[ ! -f "$CONFIG_FILE" ]]; then
    echo "ERROR: Kernel config not found: $CONFIG_FILE" >&2
    exit 1
fi

case "$SUSFS_ACTIVE" in
    0|1) ;;
    *) echo "ERROR: SUSFS_ACTIVE must be 0 or 1" >&2; exit 1 ;;
esac

case "$NOMOUNT_ENABLED" in
    true|false) ;;
    *) echo "ERROR: NOMOUNT_ENABLED must be true or false" >&2; exit 1 ;;
esac

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
KERNEL_DIR="$(cd "$SCRIPT_DIR/../kernel-6.6" && pwd)"

check_config() {
    local name="$1" expected="$2" actual

    actual="$("$KERNEL_DIR/scripts/config" \
        --file "$CONFIG_FILE" --state "$name")"

    if [[ "$actual" != "$expected" ]]; then
        echo "ERROR: CONFIG_${name}: expected ${expected}, found ${actual:-undefined}" >&2
        return 1
    fi

    echo "OK: CONFIG_${name}=${expected}"
}

echo "Checking Galaxy A14 5G kernel configuration..."
echo "Root flavor: $ROOT_FLAVOR"
echo "SUSFS enabled: $SUSFS_ACTIVE"
echo "NoMount enabled: $NOMOUNT_ENABLED"

check_config MODVERSIONS y
check_config KPROBES y
check_config OVERLAY_FS y
check_config TMPFS_XATTR y
check_config TMPFS_POSIX_ACL y
check_config KSU y
check_config SECURITY_DEFEX n

case "$ROOT_FLAVOR" in
    next)
        check_config KPROBE_EVENTS y
        check_config EXT4_FS y
        ;;
    finasu)
        check_config KALLSYMS_ALL y
        check_config KPROBE_EVENTS y
        check_config EXT4_FS y
        check_config HEADERS_INSTALL y
        ;;
    sukisu)
        check_config KPROBES y
        check_config EXT4_FS y
        ;;
    kazesu)
        check_config KPM y
        check_config KALLSYMS_ALL y
        check_config KPROBE_EVENTS y
        ;;
    bakasu)
        if [[ "$SUSFS_ACTIVE" == "1" ]]; then
            check_config KSU_TRACEPOINT_HOOK n
        else
            check_config KSU_TRACEPOINT_HOOK y
        fi
        check_config KALLSYMS_ALL y
        check_config EXT4_FS y
        ;;
    *)
        echo "ERROR: Unknown root flavor: $ROOT_FLAVOR" >&2
        exit 1
        ;;
esac

case "$ROOT_FLAVOR" in
    next|finasu|sukisu|bakasu)
        if [[ "$SUSFS_ACTIVE" == "1" ]]; then
            check_config KSU_SUSFS y
            check_config KSU_SUSFS_PRIORITY_UID_FILTER y

            if [[ "$ROOT_FLAVOR" == "sukisu" ]]; then
                check_config KSU_SUSFS_INLINE_HOOK y
            fi
        fi
        ;;
    kazesu)
        if [[ "$SUSFS_ACTIVE" == "1" ]]; then
            echo "ERROR: SUSFS is not supported for KazeSU in this integration." >&2
            exit 1
        fi
        ;;
esac

if [[ "$NOMOUNT_ENABLED" == "true" ]]; then
    check_config NOMOUNT y
fi

echo "All configuration checks passed for $ROOT_FLAVOR."
