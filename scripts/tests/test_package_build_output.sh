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

while IFS='|' read -r label manager; do
    [[ -n "$label" ]] || continue
    output_name="$(
        bash "$TMP_DIR/scripts/package_build_output.sh" \
            "$label" "6.6.127-test-release" "$TMP_DIR/fixtures/AnyKernel-fixture.zip"
    )"
    expected_name="SM-A146P-${manager}-6.6.127-MIKU-OUTPUT.zip"
    [[ "$output_name" == "$expected_name" ]] || {
        echo "Unexpected output archive for $label: $output_name" >&2
        exit 1
    }

    output_path="$TMP_DIR/out/dist/$output_name"
    unzip -tq "$output_path" >/dev/null
    expected_entries="$(printf '%s\n%s' boot.img AnyKernel-fixture.zip)"
    actual_entries="$(unzip -Z1 "$output_path")"
    [[ "$actual_entries" == "$expected_entries" ]] || {
        echo "Unexpected entries in $output_name: $actual_entries" >&2
        exit 1
    }
done <<'EOF'
KSUN|KernelSU-Next
FINASU|FinaSU
SUKISU|SukiSU-Nova
KAZESU|KazeSU
BAKASU|BakaSU
EOF

echo "Complete build-output packaging tests passed."
