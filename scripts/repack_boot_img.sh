#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STOCK_LZ4="$ROOT/prebuilts/SM-A146P/A146PXXSMEZK1/boot.img.lz4"
KERNEL_IMAGE="$ROOT/out/dist/Image"
DIST="$ROOT/out/dist"
MAGISKBOOT="${MAGISKBOOT:-magiskboot}"

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

[[ -s "$STOCK_LZ4" ]] || fail "Stock boot image is missing or empty: $STOCK_LZ4"
[[ -s "$KERNEL_IMAGE" ]] || fail "Compiled kernel image is missing or empty: $KERNEL_IMAGE"
command -v lz4 >/dev/null 2>&1 || fail "Required tool 'lz4' was not found."
command -v "$MAGISKBOOT" >/dev/null 2>&1 || fail "Required Android boot-image tool '$MAGISKBOOT' was not found."

mkdir -p "$DIST"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

STOCK_IMAGE="$WORK_DIR/stock.img"
lz4 -d -c "$STOCK_LZ4" > "$STOCK_IMAGE" ||
    fail "Could not decompress stock image: $STOCK_LZ4"
[[ -s "$STOCK_IMAGE" ]] || fail "Decompressed stock boot image is empty."
[[ "$(head -c 8 "$STOCK_IMAGE")" == "ANDROID!" ]] ||
    fail "Decompressed stock image does not have a valid Android boot-image header."

mkdir "$WORK_DIR/stock"
(
    cd "$WORK_DIR/stock"
    "$MAGISKBOOT" unpack "$STOCK_IMAGE"
) || fail "Could not unpack the stock Android boot image."
[[ -s "$WORK_DIR/stock/kernel" ]] ||
    fail "Android boot-image tool did not extract a stock kernel payload."

cp "$KERNEL_IMAGE" "$WORK_DIR/stock/kernel"
OUTPUT_IMAGE="$DIST/boot.img"
(
    cd "$WORK_DIR/stock"
    "$MAGISKBOOT" repack "$STOCK_IMAGE" "$OUTPUT_IMAGE"
) || fail "Could not repack boot.img using the stock image metadata."
[[ -s "$OUTPUT_IMAGE" ]] || fail "Repacked boot image is missing or empty."
[[ "$(head -c 8 "$OUTPUT_IMAGE")" == "ANDROID!" ]] ||
    fail "Repacked output does not have a valid Android boot-image header."

mkdir "$WORK_DIR/rebuilt"
(
    cd "$WORK_DIR/rebuilt"
    "$MAGISKBOOT" unpack "$OUTPUT_IMAGE"
) || fail "Could not unpack the rebuilt boot image for validation."
[[ -s "$WORK_DIR/rebuilt/kernel" ]] ||
    fail "Android boot-image tool did not extract the rebuilt kernel payload."
cmp -s "$KERNEL_IMAGE" "$WORK_DIR/rebuilt/kernel" ||
    fail "Kernel payload extracted from boot.img does not match out/dist/Image."

echo "Validated $OUTPUT_IMAGE with the compiled kernel payload."
