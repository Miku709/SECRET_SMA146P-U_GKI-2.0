#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
KERNEL_DIR="$ROOT/kernel-6.6"
FEATURE_SCRIPT="$ROOT/scripts/configure_optional_kernel_features.sh"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

BASE="$TMP_DIR/base"
mkdir -p "$BASE"

KCONFIG_CONFIG="$BASE/.config" \
    "$KERNEL_DIR/scripts/kconfig/merge_config.sh" -m -O "$BASE" \
    "$KERNEL_DIR/arch/arm64/configs/gki_defconfig" \
    "$ROOT/kernel/kernel_device_modules-6.6/arch/arm64/configs/mediatek-bazel_defconfig" \
    "$ROOT/kernel/kernel_device_modules-6.6/kernel/configs/mt6833_overlay.config" \
    "$ROOT/kernel/kernel_device_modules-6.6/kernel/configs/S96901AA1.config" \
    "$ROOT/kernel/kernel_device_modules-6.6/kernel/configs/S96901AA1_debug.config" \
    >/dev/null

make -s -C "$KERNEL_DIR" O="$BASE" ARCH=arm64 olddefconfig

BASE_CONFIG="$BASE/.config"

assert_state() {
    local config="$1"
    local symbol="$2"
    local expected="$3"
    local actual

    actual="$("$KERNEL_DIR/scripts/config" --file "$config" --state "$symbol")"

    [[ "$actual" == "$expected" ]] || {
        echo "FAIL: CONFIG_${symbol}: expected ${expected}, found ${actual:-undefined}" >&2
        exit 1
    }
}

run_case() {
    local name="$1"
    shift

    local dir="$TMP_DIR/$name"
    mkdir -p "$dir"
    cp "$BASE_CONFIG" "$dir/.config"

    env \
        LRU_GEN_ENABLED="${1:-false}" \
        LRU_GEN_DEFAULT_ENABLED="${2:-false}" \
        ZRAM_LZ4_ENABLED="${3:-false}" \
        ZRAM_ZSTD_ENABLED="${4:-false}" \
        IOSCHED_BFQ_ENABLED="${5:-false}" \
        MQ_IOSCHED_KYBER_ENABLED="${6:-false}" \
        MQ_IOSCHED_DEADLINE_ENABLED="${7:-false}" \
        SCHEDSTATS_ENABLED="${8:-false}" \
        HZ_1000_ENABLED="${9:-false}" \
        PREEMPT_ENABLED="${10:-false}" \
        TCP_BBR_ENABLED="${11:-false}" \
        NET_SCH_FQ_ENABLED="${12:-false}" \
        COMPILER_O2_ENABLED="${13:-true}" \
        bash "$FEATURE_SCRIPT" apply "$KERNEL_DIR" "$dir/.config" >&2

    make -s -C "$KERNEL_DIR" O="$dir" ARCH=arm64 olddefconfig

    env \
        LRU_GEN_ENABLED="${1:-false}" \
        LRU_GEN_DEFAULT_ENABLED="${2:-false}" \
        ZRAM_LZ4_ENABLED="${3:-false}" \
        ZRAM_ZSTD_ENABLED="${4:-false}" \
        IOSCHED_BFQ_ENABLED="${5:-false}" \
        MQ_IOSCHED_KYBER_ENABLED="${6:-false}" \
        MQ_IOSCHED_DEADLINE_ENABLED="${7:-false}" \
        SCHEDSTATS_ENABLED="${8:-false}" \
        HZ_1000_ENABLED="${9:-false}" \
        PREEMPT_ENABLED="${10:-false}" \
        TCP_BBR_ENABLED="${11:-false}" \
        NET_SCH_FQ_ENABLED="${12:-false}" \
        COMPILER_O2_ENABLED="${13:-true}" \
        bash "$FEATURE_SCRIPT" report "$KERNEL_DIR" "$dir/.config" >&2

    printf '%s\n' "$dir/.config"
}

# ---------------------------------------------------------
# Existing baseline tests
# ---------------------------------------------------------

baseline_config="$(run_case all-disabled)"

for symbol in LRU_GEN LRU_GEN_ENABLED CRYPTO_LZ4 CRYPTO_ZSTD IOSCHED_BFQ \
    MQ_IOSCHED_KYBER MQ_IOSCHED_DEADLINE; do
    assert_state "$baseline_config" "$symbol" \
        "$("$KERNEL_DIR/scripts/config" --file "$BASE_CONFIG" --state "$symbol")"
done

for symbol in ZRAM ZSMALLOC; do
    assert_state "$baseline_config" "$symbol" y
done

assert_state "$baseline_config" SCHEDSTATS n
assert_state "$baseline_config" LRU_GEN_STATS n

# ---------------------------------------------------------
# Existing individual feature tests
# ---------------------------------------------------------

config="$(run_case lru-gen true)"
assert_state "$config" LRU_GEN y
assert_state "$config" LRU_GEN_ENABLED n

config="$(run_case lru-gen-default false true)"
assert_state "$config" LRU_GEN y
assert_state "$config" LRU_GEN_ENABLED y

config="$(run_case zram-lz4 false false true)"
assert_state "$config" CRYPTO_LZ4 y
assert_state "$config" CRYPTO_ZSTD \
    "$("$KERNEL_DIR/scripts/config" --file "$baseline_config" --state CRYPTO_ZSTD)"

config="$(run_case zram-zstd false false false true)"
assert_state "$config" CRYPTO_ZSTD y
assert_state "$config" CRYPTO_LZ4 \
    "$("$KERNEL_DIR/scripts/config" --file "$baseline_config" --state CRYPTO_LZ4)"

config="$(run_case iosched-bfq false false false false true)"
assert_state "$config" IOSCHED_BFQ y

config="$(run_case iosched-kyber false false false false false true)"
assert_state "$config" MQ_IOSCHED_KYBER y

config="$(run_case iosched-deadline false false false false false false true)"
assert_state "$config" MQ_IOSCHED_DEADLINE y

config="$(run_case schedstats false false false false false false false true)"
assert_state "$config" SCHEDSTATS y

# ---------------------------------------------------------
# New independent feature tests
# ---------------------------------------------------------

# 1000Hz
config="$(run_case hz-1000 false false false false false false false false true)"
assert_state "$config" HZ_1000 y
grep -q '^CONFIG_HZ=1000$' "$config"

# Full preemption
config="$(run_case preempt false false false false false false false false false true)"
assert_state "$config" PREEMPT y

# BBR
config="$(run_case bbr false false false false false false false false false false true)"
assert_state "$config" TCP_CONG_ADVANCED y
assert_state "$config" TCP_CONG_BBR y
assert_state "$config" DEFAULT_BBR y
grep -q '^CONFIG_DEFAULT_TCP_CONG="bbr"$' "$config"

# Fair Queue
config="$(run_case fq false false false false false false false false false false false true)"
assert_state "$config" NET_SCHED y
assert_state "$config" NET_SCH_FQ y
assert_state "$config" NET_SCH_DEFAULT y
assert_state "$config" DEFAULT_FQ y
grep -q '^CONFIG_DEFAULT_NET_SCH="fq"$' "$config"

# Compiler -O2
config="$(run_case compiler-o2)"
assert_state "$config" CC_OPTIMIZE_FOR_PERFORMANCE y
assert_state "$config" CC_OPTIMIZE_FOR_SIZE n

# Compiler -Os
config="$(run_case compiler-os false false false false false false false false false false false false false)"
assert_state "$config" CC_OPTIMIZE_FOR_PERFORMANCE n
assert_state "$config" CC_OPTIMIZE_FOR_SIZE y

# ---------------------------------------------------------
# Existing selected combination test
# ---------------------------------------------------------

config="$(run_case selected-combination false true true true true true false true)"

assert_state "$config" LRU_GEN_ENABLED y
assert_state "$config" CRYPTO_LZ4 y
assert_state "$config" CRYPTO_ZSTD y
assert_state "$config" IOSCHED_BFQ y
assert_state "$config" MQ_IOSCHED_KYBER y
assert_state "$config" SCHEDSTATS y
assert_state "$config" LRU_GEN_STATS n

echo "All optional kernel configuration tests passed."
