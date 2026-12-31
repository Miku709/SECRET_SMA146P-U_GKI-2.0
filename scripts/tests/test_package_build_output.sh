
#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

mkdir -p "$TMP_DIR/scripts" "$TMP_DIR/out/dist" "$TMP_DIR/fixtures"
cp "$ROOT/scripts/package_build_output.sh" "$TMP_DIR/scripts/"

printf 'ANDROID!test boot image\n' > "$TMP_DIR/out/dist/boot.img"
BOOT_SHA="$(sha256sum "$TMP_DIR/out/dist/boot.img" | cut -d' ' -f1)"

while IFS='|' read -r label package_id features; do
    [[ -n "$label" ]] || continue

    fixture_name="MIKU-SM-A146P-${package_id}-${features}-6.6.127.zip"
    fixture="$TMP_DIR/fixtures/$fixture_name"

    printf 'AnyKernel fixture for %s\n' "$label" > "$TMP_DIR/fixtures/anykernel.txt"

    (
        cd "$TMP_DIR/fixtures"
        zip -q "$fixture" anykernel.txt
    )

    AK_SHA="$(sha256sum "$fixture" | cut -d' ' -f1)"

    output="$(
        bash "$TMP_DIR/scripts/package_build_output.sh" \
            "$label" "6.6.127-test-release" "$fixture"
    )"

    expected="SM-A146P-${package_id}-${features}-6.6.127.zip"
    tar_name="SM-A146P-${package_id}-boot.tar"
    ak_name="SM-A146P-${package_id}-anykernel3.zip"

    [[ "$output" == "$expected" ]] ||
        { echo "Incorrect output name: $output"; exit 1; }

    archive="$TMP_DIR/out/dist/$output"

    unzip -tq "$archive" >/dev/null

    expected_entries="$(printf '%s\n%s' "$tar_name" "$ak_name")"
    actual_entries="$(unzip -Z1 "$archive")"

    [[ "$actual_entries" == "$expected_entries" ]] ||
        { echo "Incorrect archive contents: $actual_entries"; exit 1; }

    unzip -p "$archive" "$tar_name" > "$TMP_DIR/test.tar"

    [[ "$(tar -tf "$TMP_DIR/test.tar")" == "boot.img" ]]

    tar -xOf "$TMP_DIR/test.tar" boot.img |
        cmp - "$TMP_DIR/out/dist/boot.img"

    unzip -p "$archive" "$ak_name" | cmp - "$fixture"

    if unzip -Z1 "$archive" | grep -Fxq boot.img; then
        echo "Standalone boot.img should not be inside OUTPUT ZIP"
        exit 1
    fi

    [[ "$(sha256sum "$TMP_DIR/out/dist/boot.img" | cut -d' ' -f1)" == "$BOOT_SHA" ]]
    [[ "$(sha256sum "$fixture" | cut -d' ' -f1)" == "$AK_SHA" ]]

done <<'EOF'
KSUN|KSUN12345|BUILT-IN-SUSFS-NOMOUNT
FINASU|FINASU33475|BUILT-IN-SUSFS-NOMOUNT
SUKISU|SUKISU12345|BUILT-IN-SUSFS-NOMOUNT
KAZESU|KAZESU12345|BUILT-IN-NOMOUNT
BAKASU|BAKASU12345|BUILT-IN-SUSFS-NOMOUNT
EOF

echo "Complete build-output packaging tests passed."
