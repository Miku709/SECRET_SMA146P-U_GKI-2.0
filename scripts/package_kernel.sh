#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ROOT_FLAVOR="${1:?Usage: $0 <root-flavor> <manager-commit>}"
MANAGER_COMMIT="${2:?Missing root manager commit}"
DIST="$ROOT/out/dist"
IMAGE="$DIST/Image"
ANYKERNEL_URL=https://github.com/osm0sis/AnyKernel3.git

[[ "$ROOT_FLAVOR" =~ ^(next|finasu|sukisu|kazesu|bakasu)$ ]] ||
    { echo "ERROR: Unknown root flavor: $ROOT_FLAVOR" >&2; exit 1; }
[[ "$MANAGER_COMMIT" =~ ^[0-9a-f]{40}$ ]] ||
    { echo "ERROR: Invalid root manager commit: $MANAGER_COMMIT" >&2; exit 1; }
[[ -s "$IMAGE" ]] || { echo "ERROR: Kernel Image is missing: $IMAGE" >&2; exit 1; }

SOURCE_COMMIT="$(git -C "$ROOT" rev-parse --short=12 HEAD)"
PACKAGE="SM-A146P-6.6.127-${ROOT_FLAVOR}-${SOURCE_COMMIT}.zip"
STAGING="$(mktemp -d "$ROOT/out/anykernel-package.XXXXXX")"
trap 'rm -rf "$STAGING"' EXIT

git clone --quiet --depth=1 "$ANYKERNEL_URL" "$STAGING/ak3"
rm -rf "$STAGING/ak3/.git" "$STAGING/ak3/.github" \
    "$STAGING/ak3/modules" "$STAGING/ak3/patch" "$STAGING/ak3/ramdisk" \
    "$STAGING/ak3/README.md"
cp "$ROOT/scripts/anykernel/anykernel.sh" "$STAGING/ak3/anykernel.sh"
chmod 0755 "$STAGING/ak3/anykernel.sh"
cp "$IMAGE" "$STAGING/ak3/Image"

(
    cd "$STAGING/ak3"
    zip -qr "$DIST/$PACKAGE" . -x '*.placeholder'
)

unzip -t "$DIST/$PACKAGE"
unzip -p "$DIST/$PACKAGE" Image | cmp - "$IMAGE"
unzip -p "$DIST/$PACKAGE" anykernel.sh |
    cmp - "$ROOT/scripts/anykernel/anykernel.sh"
printf 'Package: %s\nManager commit: %s\n' "$PACKAGE" "$MANAGER_COMMIT" |
    tee "$DIST/package-manifest.txt"
