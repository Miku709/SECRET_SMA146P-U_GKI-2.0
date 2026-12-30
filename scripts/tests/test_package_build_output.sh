#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

mkdir -p "$TMP_DIR/scripts" "$TMP_DIR/out/dist" "$TMP_DIR/fixtures"
cp "$ROOT/scripts/package_build_output.sh" "$TMP_DIR/scripts/"
printf 'ANDROID!test boot image\n' > "$TMP_DIR/out/dist/boot.img"
printf 'AnyKernel fixture\n' > "$TMP_DIR/fixtures/anykernel.txt"
(
    cd "$TMP_DIR/fixtures"
    zip -q "$TMP_DIR/fixtures/AnyKernel-fixture.zip" anykernel.txt
)
BOOT_IMAGE_SHA256="$(sha256sum "$TMP_DIR/out/dist/boot.img")"
ANYKERNEL_SHA256="$(sha256sum "$TMP_DIR/fixtures/AnyKernel-fixture.zip")"

while IFS='|' read -r label manager; do
    [[ -n "$label" ]] || continue
    output_name="$(
        bash "$TMP_DIR/scripts/package_build_output.sh" \
            "$label" "6.6.127-test-release" "$TMP_DIR/fixtures/AnyKernel-fixture.zip"
    )"
    expected_name="SM-A146P-${manager}-6.6.127-MIKU-OUTPUT.zip"
    expected_tar="SM-A146P-${manager}-6.6.127-MIKU.tar"
    [[ "$output_name" == "$expected_name" ]] || {
        echo "Unexpected output archive for $label: $output_name" >&2
        exit 1
    }

    output_path="$TMP_DIR/out/dist/$output_name"
    unzip -tq "$output_path" >/dev/null
    expected_entries="$(printf '%s\n%s\n%s' boot.img "$expected_tar" AnyKernel-fixture.zip)"
    actual_entries="$(unzip -Z1 "$output_path")"
    [[ "$actual_entries" == "$expected_entries" ]] || {
        echo "Unexpected entries in $output_name: $actual_entries" >&2
        exit 1
    }

    tar_path="$TMP_DIR/$expected_tar"
    unzip -p "$output_path" "$expected_tar" > "$tar_path"
    [[ "$(tar -tf "$tar_path")" == "boot.img" ]] || {
        echo "Unexpected entries in $expected_tar" >&2
        exit 1
    }
    tar -xOf "$tar_path" boot.img | cmp - "$TMP_DIR/out/dist/boot.img"
    unzip -p "$output_path" boot.img | cmp - "$TMP_DIR/out/dist/boot.img"
    unzip -p "$output_path" AnyKernel-fixture.zip | cmp - "$TMP_DIR/fixtures/AnyKernel-fixture.zip"
    [[ "$(sha256sum "$TMP_DIR/out/dist/boot.img")" == "$BOOT_IMAGE_SHA256" ]]
    [[ "$(sha256sum "$TMP_DIR/fixtures/AnyKernel-fixture.zip")" == "$ANYKERNEL_SHA256" ]]
done <<'EOF'
KSUN|KernelSU-Next
FINASU|FinaSU
SUKISU|SukiSU-Nova
KAZESU|KazeSU
BAKASU|BakaSU
EOF

echo "Complete build-output packaging tests passed."
