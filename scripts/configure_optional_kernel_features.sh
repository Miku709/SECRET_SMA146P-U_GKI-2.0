#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-}"
KERNEL_DIR="${2:-}"
CONFIG_FILE="${3:-}"

if [[ "$MODE" != "apply" && "$MODE" != "report" ]] ||
    [[ -z "$KERNEL_DIR" || -z "$CONFIG_FILE" ]]; then
    echo "Usage: $0 <apply|report> <kernel-source> <kernel-config>" >&2
    exit 2
fi

[[ -d "$KERNEL_DIR" ]] || {
    echo "ERROR: Kernel source not found: $KERNEL_DIR" >&2
    exit 1
}

[[ -f "$CONFIG_FILE" ]] || {
    echo "ERROR: Kernel config not found: $CONFIG_FILE" >&2
    exit 1
}

options=(
    lru_gen
    lru_gen_enabled
    zram_lz4
    zram_zstd
    iosched_bfq
    mq_iosched_kyber
    mq_iosched_deadline
    schedstats
    hz_1000
    preempt
    tcp_bbr
    net_sch_fq
    compiler_o2
    zram
)

symbols=(
    LRU_GEN
    LRU_GEN_ENABLED
    CRYPTO_LZ4
    CRYPTO_ZSTD
    IOSCHED_BFQ
    MQ_IOSCHED_KYBER
    MQ_IOSCHED_DEADLINE
    SCHEDSTATS
    HZ_1000
    PREEMPT
    TCP_CONG_BBR
    NET_SCH_FQ
    CC_OPTIMIZE_FOR_PERFORMANCE
    ZRAM
)

requested=(
    "${LRU_GEN_ENABLED:-false}"
    "${LRU_GEN_DEFAULT_ENABLED:-false}"
    "${ZRAM_LZ4_ENABLED:-false}"
    "${ZRAM_ZSTD_ENABLED:-false}"
    "${IOSCHED_BFQ_ENABLED:-false}"
    "${MQ_IOSCHED_KYBER_ENABLED:-false}"
    "${MQ_IOSCHED_DEADLINE_ENABLED:-false}"
    "${SCHEDSTATS_ENABLED:-false}"
    "${HZ_1000_ENABLED:-false}"
    "${PREEMPT_ENABLED:-false}"
    "${TCP_BBR_ENABLED:-false}"
    "${NET_SCH_FQ_ENABLED:-false}"
    "${COMPILER_O2_ENABLED:-true}"
    "${ZRAM_ENABLED:-true}"
)

for value in "${requested[@]}"; do
    case "$value" in
        true|false) ;;
        *)
            echo "ERROR: Optional feature inputs must be true or false; found '$value'." >&2
            exit 2
            ;;
    esac
done

kconfig_symbol_exists() {
    local symbol="$1"

    grep -R -q \
        --include='Kconfig*' \
        -E "^[[:space:]]*(menuconfig|config)[[:space:]]+${symbol}([[:space:]]|$)" \
        "$KERNEL_DIR"
}

get_state() {
    "$KERNEL_DIR/scripts/config" \
        --file "$CONFIG_FILE" --state "$1"
}

set_state() {
    local symbol="$1"
    local value="$2"

    if [[ "$value" == "y" ]]; then
        "$KERNEL_DIR/scripts/config" --file "$CONFIG_FILE" --enable "$symbol"
    else
        "$KERNEL_DIR/scripts/config" --file "$CONFIG_FILE" --disable "$symbol"
    fi
}

requested_lru_gen=false

for index in 0 1; do
    if [[ "${requested[$index]}" == "true" ]]; then
        requested_lru_gen=true
    fi
done

if [[ "$MODE" == "apply" ]]; then

    for index in "${!options[@]}"; do
        if [[ "${requested[$index]}" == "true" ]] &&
            ! kconfig_symbol_exists "${symbols[$index]}"; then
            echo "UNAVAILABLE: ${options[$index]} requested, but CONFIG_${symbols[$index]} is not defined." >&2
        fi
    done

    # MGLRU
    if [[ "$requested_lru_gen" == "true" ]]; then
        if kconfig_symbol_exists LRU_GEN; then
            value=n
            [[ "${requested[0]}" == "true" || "${requested[1]}" == "true" ]] && value=y
            set_state LRU_GEN "$value"
        fi

        if kconfig_symbol_exists LRU_GEN_ENABLED; then
            value=n
            [[ "${requested[1]}" == "true" ]] && value=y
            set_state LRU_GEN_ENABLED "$value"
        fi
    fi

    # Existing optional features
    for index in 2 3 4 5 6; do
        if [[ "${requested[$index]}" == "true" ]] &&
            kconfig_symbol_exists "${symbols[$index]}"; then
            set_state "${symbols[$index]}" y
        fi
    done

    # Scheduler statistics
    if kconfig_symbol_exists SCHEDSTATS; then
        if [[ "${requested[7]}" == "true" ]]; then
            set_state SCHEDSTATS y
        else
            set_state SCHEDSTATS n
        fi
    fi

    # 1000Hz timer frequency
    if [[ "${requested[8]}" == "true" ]] &&
        kconfig_symbol_exists HZ_1000; then
        set_state HZ_1000 y
    fi

    # Full kernel preemption
    if [[ "${requested[9]}" == "true" ]] &&
        kconfig_symbol_exists PREEMPT; then
        set_state PREEMPT y
    fi

    # BBR requires advanced congestion control.
    if [[ "${requested[10]}" == "true" ]]; then
        for symbol in TCP_CONG_ADVANCED TCP_CONG_BBR DEFAULT_BBR; do
            kconfig_symbol_exists "$symbol" || {
                echo "ERROR: BBR dependency CONFIG_${symbol} is unavailable." >&2
                exit 1
            }
        done

        set_state TCP_CONG_ADVANCED y
        set_state TCP_CONG_BBR y
        set_state DEFAULT_BBR y
    fi

        # Fair Queue scheduler
    if [[ "${requested[11]}" == "true" ]]; then
        kconfig_symbol_exists NET_SCHED || {
            echo "ERROR: CONFIG_NET_SCHED is unavailable." >&2
            exit 1
        }

        kconfig_symbol_exists NET_SCH_FQ || {
            echo "ERROR: CONFIG_NET_SCH_FQ is unavailable." >&2
            exit 1
        }

        set_state NET_SCHED y
        set_state NET_SCH_FQ y

        kconfig_symbol_exists NET_SCH_DEFAULT || {
            echo "ERROR: CONFIG_NET_SCH_DEFAULT is unavailable." >&2
            exit 1
        }

        kconfig_symbol_exists DEFAULT_FQ || {
            echo "ERROR: CONFIG_DEFAULT_FQ is unavailable." >&2
            exit 1
        }

        set_state NET_SCH_DEFAULT y
        set_state DEFAULT_FQ y
    fi

    # Compiler optimization choice.
    # Enabled = -O2. Disabled = -Os.
    if ! kconfig_symbol_exists CC_OPTIMIZE_FOR_PERFORMANCE ||
        ! kconfig_symbol_exists CC_OPTIMIZE_FOR_SIZE; then
        echo "ERROR: Compiler optimization choices are unavailable." >&2
        exit 1
    fi

    if [[ "${requested[12]}" == "true" ]]; then
        set_state CC_OPTIMIZE_FOR_PERFORMANCE y
        set_state CC_OPTIMIZE_FOR_SIZE n
    else
        set_state CC_OPTIMIZE_FOR_PERFORMANCE n
        set_state CC_OPTIMIZE_FOR_SIZE y
    fi

        # ZRAM and ZSMALLOC
if [[ "${requested[13]}" == "true" ]]; then
    for symbol in ZRAM ZSMALLOC; do
        kconfig_symbol_exists "$symbol" || {
            echo "ERROR: Required CONFIG_${symbol} is unavailable." >&2
            exit 1
        }
        set_state "$symbol" y
    done
else
    for symbol in ZRAM ZSMALLOC; do
        kconfig_symbol_exists "$symbol" || continue
        set_state "$symbol" n
    done
fi

    # Avoid optional MGLRU statistics overhead.
    if kconfig_symbol_exists LRU_GEN_STATS; then
        set_state LRU_GEN_STATS n
    fi

    exit 0
fi

unavailable=0

printf '%-22s %-10s %-18s %s\n' \
    OPTION REQUESTED RESOLVED STATUS

for index in "${!options[@]}"; do
    option="${options[$index]}"
    symbol="${symbols[$index]}"
    want="${requested[$index]}"

    if ! kconfig_symbol_exists "$symbol"; then
        state=unavailable
        status="UNAVAILABLE: CONFIG_${symbol} is not defined"
        [[ "$want" == "true" ]] && unavailable=1

    else
        state="$(get_state "$symbol")"
        status=baseline

        if [[ "$option" == "compiler_o2" ]]; then
            if [[ "$want" == "true" ]]; then
                if [[ "$state" == "y" ]]; then
                    status="enabled (-O2)"
                else
                    status="UNAVAILABLE: -O2 not selected"
                    unavailable=1
                fi
            else
                if [[ "$state" == "n" ]] &&
                    [[ "$(get_state CC_OPTIMIZE_FOR_SIZE)" == "y" ]]; then
                    status="disabled (-Os)"
                else
                    status="ERROR: -Os not selected"
                    unavailable=1
                fi
            fi

        elif [[ "$want" == "true" ]]; then
            if [[ "$state" == "y" ]]; then
                status=enabled
            else
                status="UNAVAILABLE: Kconfig resolved to ${state:-undefined}"
                unavailable=1
            fi
        fi
    fi

    printf '%-22s %-10s %-18s %s\n' \
        "$option" "$want" "$state" "$status"
done

# Verify the complete BBR selection.
if [[ "${requested[10]}" == "true" ]]; then
    for symbol in TCP_CONG_ADVANCED TCP_CONG_BBR DEFAULT_BBR; do
        state="$(get_state "$symbol")"

        if [[ "$state" != "y" ]]; then
            echo "ERROR: CONFIG_${symbol} did not resolve to y." >&2
            unavailable=1
        fi
    done

    default_tcp="$(sed -n 's/^CONFIG_DEFAULT_TCP_CONG=//p' "$CONFIG_FILE")"

    if [[ "$default_tcp" != '"bbr"' ]]; then
        echo "ERROR: Default TCP congestion control is not BBR: ${default_tcp:-undefined}" >&2
        unavailable=1
    fi
fi

# Verify HZ resolved to 1000.
if [[ "${requested[8]}" == "true" ]]; then
    hz_value="$(sed -n 's/^CONFIG_HZ=//p' "$CONFIG_FILE")"

    if [[ "$hz_value" != "1000" ]]; then
        echo "ERROR: CONFIG_HZ resolved to ${hz_value:-undefined}, expected 1000." >&2
        unavailable=1
    else
        echo "Verified CONFIG_HZ=1000"
    fi
fi

if kconfig_symbol_exists LRU_GEN_STATS; then
    state="$(get_state LRU_GEN_STATS)"

    printf '%-22s %-10s %-18s %s\n' \
        LRU_GEN_STATS false "$state" \
        "$([[ "$state" == "n" ]] && echo disabled || echo unexpected)"

    [[ "$state" == "n" ]] || unavailable=1
fi

for symbol in ZRAM ZSMALLOC; do
    state="$(get_state "$symbol")"
    status="built-in"

    if [[ "$state" != "y" ]]; then
        status="ERROR: expected built-in"
        unavailable=1
    fi

    printf '%-22s %-10s %-18s %s\n' \
        "$symbol" true "$state" "$status"
done

if [[ "$unavailable" -ne 0 ]]; then
    echo "ERROR: One or more requested optional features are unavailable; refusing to build." >&2
    exit 1
fi

# Verify and report FQ default selection.
if [[ "${requested[11]}" == "true" ]]; then
    for symbol in NET_SCHED NET_SCH_FQ NET_SCH_DEFAULT DEFAULT_FQ; do
        state="$(get_state "$symbol")"
        status="OK"

        if [[ "$state" != "y" ]]; then
            status="ERROR: expected y"
            unavailable=1
        fi

        printf '%-22s %-10s %-18s %s\n' \
            "$symbol" true "$state" "$status"
    done

    default_qdisc="$(sed -n 's/^CONFIG_DEFAULT_NET_SCH=//p' "$CONFIG_FILE")"

    if [[ "$default_qdisc" != '"fq"' ]]; then
        echo "ERROR: Expected default qdisc fq, found ${default_qdisc:-undefined}." >&2
        unavailable=1
    else
        printf '%-22s %-10s %-18s %s\n' \
            DEFAULT_NET_SCH true "$default_qdisc" OK
    fi
fi

if [[ "$unavailable" -ne 0 ]]; then
    echo "ERROR: One or more requested optional features failed verification." >&2
    exit 1
fi

echo "All requested optional kernel features resolved successfully."
