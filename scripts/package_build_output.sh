#!/usr/bin/env bash
set -euo pipefail

ROOT_LABEL="${1:?Usage: $0 <root-manager-label> <kernel-release> <anykernel-zip>}"
KERNEL_RELEASE="${2:?Usage: $0 <root-manager-label> <kernel-release> <anykernel-zip>}"
ANYKERNEL_ZIP="${3:?Usage: $0 <root-manager-label> <kernel-release> <anykernel-zip>}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="$ROOT/out/dist"
BOOT_IMAGE="$DIST/boot.img"

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

case "$ROOT_LABEL" in
    KSUN|KernelSU-Next) MANAGER_NAME="KernelSU-Next" ;;
    FINASU|FinaSU) MANAGER_NAME="FinaSU" ;;
    SUKISU|SukiSU-Nova) MANAGER_NAME="SukiSU-Nova" ;;
    KAZESU|KazeSU) MANAGER_NAME="KazeSU" ;;
    BAKASU|BakaSU) MANAGER_NAME="BakaSU" ;;
    *) fail "Unsupported root-manager label: $ROOT_LABEL" ;;
esac

case "$KERNEL_RELEASE" in
    6.6.127|6.6.127-*) KERNEL_VERSION="6.6.127" ;;
    *) fail "Unexpected kernel release: $KERNEL_RELEASE" ;;
esac

[[ -s "$BOOT_IMAGE" ]] || fail "Repacked boot image is missing or empty: $BOOT_IMAGE"
[[ "$(head -c 8 "$BOOT_IMAGE")" == "ANDROID!" ]] ||
    fail "Boot image does not have a valid Android boot-image header: $BOOT_IMAGE"
[[ -s "$ANYKERNEL_ZIP" ]] || fail "AnyKernel ZIP is missing or empty: $ANYKERNEL_ZIP"
[[ "$ANYKERNEL_ZIP" == *.zip ]] || fail "AnyKernel package must be a ZIP file: $ANYKERNEL_ZIP"
command -v zip >/dev/null 2>&1 || fail "Required tool 'zip' was not found."
command -v unzip >/dev/null 2>&1 || fail "Required tool 'unzip' was not found."
command -v tar >/dev/null 2>&1 || fail "Required tool 'tar' was not found."
unzip -tq "$ANYKERNEL_ZIP" >/dev/null ||
    fail "AnyKernel ZIP failed ZIP validation: $ANYKERNEL_ZIP"

TAR_NAME="SM-A146P-${MANAGER_NAME}-${KERNEL_VERSION}-MIKU.tar"
OUTPUT_NAME="SM-A146P-${MANAGER_NAME}-${KERNEL_VERSION}-MIKU-OUTPUT.zip"
TEMP_DIR="$(mktemp -d "$DIST/.package-build-output.XXXXXX")"
trap 'rm -rf "$TEMP_DIR"' EXIT
TEMP_ZIP="$TEMP_DIR/$OUTPUT_NAME"
TEMP_TAR="$TEMP_DIR/$TAR_NAME"

tar --format=ustar -cf "$TEMP_TAR" -C "$DIST" boot.img ||
    fail "Could not create Odin TAR archive: $TAR_NAME"
TAR_ENTRIES="$(tar -tf "$TEMP_TAR")"
[[ "$TAR_ENTRIES" == "boot.img" ]] ||
    fail "Odin TAR archive does not contain exactly boot.img: $TAR_NAME"
tar -xOf "$TEMP_TAR" boot.img | cmp - "$BOOT_IMAGE" ||
    fail "Odin TAR boot.img does not match the generated boot image: $TAR_NAME"

zip -j -q "$TEMP_ZIP" "$BOOT_IMAGE" "$TEMP_TAR" "$ANYKERNEL_ZIP" ||
    fail "Could not create outer build archive: $OUTPUT_NAME"
unzip -tq "$TEMP_ZIP" >/dev/null ||
    fail "Outer build archive failed ZIP validation: $OUTPUT_NAME"

EXPECTED_ENTRIES="$(printf '%s\n%s\n%s' boot.img "$TAR_NAME" "$(basename "$ANYKERNEL_ZIP")")"
ACTUAL_ENTRIES="$(unzip -Z1 "$TEMP_ZIP")"
[[ "$ACTUAL_ENTRIES" == "$EXPECTED_ENTRIES" ]] ||
    fail "Outer archive entries do not match the expected boot.img, Odin TAR, and AnyKernel ZIP."

mv -f "$TEMP_ZIP" "$DIST/$OUTPUT_NAME"
echo "$OUTPUT_NAME"
