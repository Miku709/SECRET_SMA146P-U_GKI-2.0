#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

for flavor in next finasu sukisu kazesu bakasu; do
    case "$flavor" in
        next) config="$ROOT/scripts/configs/ksu.config" ;;
        kazesu) config="$ROOT/scripts/configs/kazesu.configs" ;;
        *) config="$ROOT/scripts/configs/$flavor.config" ;;
    esac
    [[ -s "$config" ]] || {
        echo "Missing root configuration for $flavor: $config" >&2
        exit 1
    }
    grep -q '^CONFIG_KSU=y$' "$config" || {
        echo "$flavor configuration does not enable built-in KSU" >&2
        exit 1
    }
done

grep -q '^CONFIG_KPROBE_EVENTS=y$' "$ROOT/scripts/configs/ksu.config"
grep -q '^CONFIG_HEADERS_INSTALL=y$' "$ROOT/scripts/configs/finasu.config"
grep -q '^CONFIG_KPROBES=y$' "$ROOT/scripts/configs/sukisu.config"
grep -q '^CONFIG_KPM=y$' "$ROOT/scripts/configs/kazesu.configs"
grep -q '^CONFIG_KALLSYMS_ALL=y$' "$ROOT/scripts/configs/bakasu.config"
grep -q '^CONFIG_CPU_FREQ_DEFAULT_GOV_SCHEDUTIL=y$' "$ROOT/scripts/configs/performance.config"
grep -q '^CONFIG_CPU_FREQ_GOV_SCHEDUTIL=y$' "$ROOT/scripts/configs/performance.config"
grep -q '^# CONFIG_SCHEDSTATS is not set$' "$ROOT/scripts/configs/performance.config"

for flavor in next finasu sukisu kazesu bakasu; do
    config="$TMP_DIR/$flavor.config"
    cat > "$config" <<'EOF'
CONFIG_MODVERSIONS=y
CONFIG_KPROBES=y
CONFIG_OVERLAY_FS=y
CONFIG_TMPFS_XATTR=y
CONFIG_TMPFS_POSIX_ACL=y
CONFIG_KSU=y
# CONFIG_SECURITY_DEFEX is not set
EOF
    case "$flavor" in
        next)
            printf 'CONFIG_KPROBE_EVENTS=y\nCONFIG_EXT4_FS=y\n' >> "$config"
            ;;
        finasu)
            printf 'CONFIG_KALLSYMS_ALL=y\nCONFIG_KPROBE_EVENTS=y\nCONFIG_EXT4_FS=y\nCONFIG_HEADERS_INSTALL=y\n' >> "$config"
            ;;
        sukisu)
            printf 'CONFIG_EXT4_FS=y\n' >> "$config"
            ;;
        kazesu)
            printf 'CONFIG_KPM=y\nCONFIG_KALLSYMS_ALL=y\nCONFIG_KPROBE_EVENTS=y\n' >> "$config"
            ;;
        bakasu)
            printf 'CONFIG_KSU_TRACEPOINT_HOOK=y\nCONFIG_KALLSYMS_ALL=y\nCONFIG_EXT4_FS=y\n' >> "$config"
            ;;
    esac
    bash "$ROOT/scripts/check_kernel_config.sh" "$config" "$flavor" >/dev/null
done

if grep -R -n -E 'CONFIG_[A-Z0-9_]*(SUSFS|NOMOUNT)|CONFIG_NOMOUNT' \
    --exclude='susfs.config' \
    --exclude='nomount.config' \
    "$ROOT/scripts/configs" "$ROOT/scripts/anykernel"; then
    echo "Unsupported configuration found in copied build assets" >&2
    exit 1
fi

DROIDSPACES_ENABLED=true \
    bash "$ROOT/scripts/generate_droidspaces_config.sh" "$TMP_DIR/droidspaces.config"
for symbol in SYSVIPC POSIX_MQUEUE IPC_NS PID_NS USER_NS DEVTMPFS \
    NETFILTER_XT_MATCH_ADDRTYPE NETFILTER_XT_TARGET_LOG \
    IP_NF_TARGET_REJECT IP6_NF_TARGET_REJECT NETFILTER_XT_MATCH_RECENT \
    IP_SET IP_SET_HASH_IP IP_SET_HASH_NET NETFILTER_XT_SET; do
    grep -q "^CONFIG_${symbol}=y$" "$TMP_DIR/droidspaces.config"
done
bash "$ROOT/scripts/verify_droidspaces_config.sh" \
    "$TMP_DIR/droidspaces.config" true >/dev/null

DROIDSPACES_ENABLED=false \
    bash "$ROOT/scripts/generate_droidspaces_config.sh" "$TMP_DIR/disabled.config"
[[ ! -s "$TMP_DIR/disabled.config" ]]

for script in \
    "$ROOT/build_kernel.sh" "$ROOT/scripts/build_ksu.sh" \
    "$ROOT/scripts/check_kernel_config.sh" \
    "$ROOT/scripts/generate_droidspaces_config.sh" \
    "$ROOT/scripts/verify_droidspaces_config.sh"; do
    bash -n "$script"
done


# ---------------------------------------------------------
# AnyKernel package filename resolver tests
# ---------------------------------------------------------

RESOLVER="$ROOT/scripts/resolve_anykernel_filename.sh"

ACTUAL_RELEASE="6.6.127-4k-android15-8-A146PXXULEZJ3-dirty-MAJESTY"

EXPECTED="MIKU-SM-A146P-FINASU30001-BUILT-IN-SUSFS-NOMOUNT-6.6.127.zip"

ACTUAL="$(
    bash "$RESOLVER" FINASU 30001 "$ACTUAL_RELEASE"
)"

[[ "$ACTUAL" == "$EXPECTED" ]] || {
    echo "AnyKernel filename resolver returned an unexpected filename." >&2
    echo "Expected: $EXPECTED" >&2
    echo "Actual:   $ACTUAL" >&2
    exit 1
}

# Reject unrelated kernel versions.
if bash "$RESOLVER" FINASU 30001 \
    "6.6.89-test-release" >/dev/null 2>&1; then
    echo "Resolver incorrectly accepted an unsupported kernel version." >&2
    exit 1
fi

echo "AnyKernel package filename resolver tests passed."


echo "Root flavor and included configuration assets passed."
