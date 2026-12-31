
#!/usr/bin/env bash
set -euo pipefail

ROOT_LABEL="${1:?Missing root-manager label}"
KERNEL_RELEASE="${2:?Missing kernel release}"
ANYKERNEL_ZIP="${3:?Missing AnyKernel ZIP}"

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="$ROOT/out/dist"
BOOT_IMAGE="$DIST/boot.img"

fail() {
    echo "ERROR: $*" >&2
    exit 1
}

case "$ROOT_LABEL" in
    KSUN|KernelSU-Next|FINASU|FinaSU|SUKISU|SukiSU-Nova|KAZESU|KazeSU|BAKASU|BakaSU) ;;
    *) fail "Unsupported root-manager label: $ROOT_LABEL" ;;
esac

case "$KERNEL_RELEASE" in
    6.6.127|6.6.127-*) ;;
    *) fail "Unexpected kernel release: $KERNEL_RELEASE" ;;
esac

[[ -s "$BOOT_IMAGE" ]] || fail "Missing boot.img"
[[ "$(head -c 8 "$BOOT_IMAGE")" == "ANDROID!" ]] ||
    fail "Invalid Android boot image"

[[ -s "$ANYKERNEL_ZIP" ]] || fail "Missing AnyKernel ZIP"
[[ "$ANYKERNEL_ZIP" == *.zip ]] || fail "AnyKernel package must be a ZIP"

for tool in zip unzip tar; do
    command -v "$tool" >/dev/null 2>&1 || fail "Missing tool: $tool"
done

unzip -tq "$ANYKERNEL_ZIP" >/dev/null ||
    fail "AnyKernel ZIP validation failed"

AK_NAME="$(basename "$ANYKERNEL_ZIP")"

[[ "$AK_NAME" == MIKU-SM-A146P-*.zip ]] ||
    fail "Unexpected AnyKernel filename: $AK_NAME"

# Derive all output names from the existing AnyKernel filename.
OUTPUT_NAME="${AK_NAME#MIKU-}"
OUTPUT_STEM="${OUTPUT_NAME%.zip}"
PACKAGE_ID="${OUTPUT_STEM%%-BUILT-IN*}"

[[ "$OUTPUT_NAME" == SM-A146P-*.zip ]] ||
    fail "Could not derive output filename"

[[ "$PACKAGE_ID" != "$OUTPUT_STEM" ]] ||
    fail "Could not derive package identifier"

TAR_NAME="${PACKAGE_ID}-boot.tar"
ANYKERNEL_NAME="${PACKAGE_ID}-anykernel3.zip"

TEMP_DIR="$(mktemp -d "$DIST/.package-output.XXXXXX")"
trap 'rm -rf "$TEMP_DIR"' EXIT

TEMP_TAR="$TEMP_DIR/$TAR_NAME"
TEMP_AK="$TEMP_DIR/$ANYKERNEL_NAME"
TEMP_ZIP="$TEMP_DIR/$OUTPUT_NAME"

# Create Odin TAR containing boot.img.
tar --format=ustar -cf "$TEMP_TAR" -C "$DIST" boot.img

[[ "$(tar -tf "$TEMP_TAR")" == "boot.img" ]] ||
    fail "Invalid TAR contents"

tar -xOf "$TEMP_TAR" boot.img | cmp - "$BOOT_IMAGE" ||
    fail "TAR boot.img does not match generated boot.img"

# Rename the AnyKernel package inside the final archive.
cp "$ANYKERNEL_ZIP" "$TEMP_AK"

# Final archive contains only TAR and AnyKernel ZIP.
(
    cd "$TEMP_DIR"
    zip -q "$TEMP_ZIP" "$TAR_NAME" "$ANYKERNEL_NAME"
)

unzip -tq "$TEMP_ZIP" >/dev/null ||
    fail "Final OUTPUT ZIP validation failed"

EXPECTED="$(printf '%s\n%s' "$TAR_NAME" "$ANYKERNEL_NAME")"
ACTUAL="$(unzip -Z1 "$TEMP_ZIP")"

[[ "$ACTUAL" == "$EXPECTED" ]] ||
    fail "Unexpected OUTPUT ZIP contents: $ACTUAL"

# Validate the TAR inside the final ZIP.
unzip -p "$TEMP_ZIP" "$TAR_NAME" > "$TEMP_DIR/verify.tar"

[[ "$(tar -tf "$TEMP_DIR/verify.tar")" == "boot.img" ]] ||
    fail "Invalid embedded Odin TAR"

tar -xOf "$TEMP_DIR/verify.tar" boot.img | cmp - "$BOOT_IMAGE" ||
    fail "Embedded TAR boot.img verification failed"

# Validate the renamed AnyKernel ZIP.
unzip -p "$TEMP_ZIP" "$ANYKERNEL_NAME" | cmp - "$ANYKERNEL_ZIP" ||
    fail "Embedded AnyKernel ZIP does not match original"

mv -f "$TEMP_ZIP" "$DIST/$OUTPUT_NAME"

echo "$OUTPUT_NAME"
