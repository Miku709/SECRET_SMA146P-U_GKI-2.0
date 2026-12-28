#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCE_ROOT="${1:?Usage: $0 <source-root> <root-flavor> <manager-kernel-dir> <manager-version> <overlay>}"
ROOT_FLAVOR="${2:?Missing root flavor}"
MANAGER_KERNEL_DIR="${3:?Missing manager kernel source directory}"
MANAGER_VERSION="${4:?Missing manager version}"
OVERLAY="${5:?Missing KLEAF defconfig overlay}"
SOURCE_ROOT="$(cd "$SOURCE_ROOT" && pwd)"
DEVICE_MODULES_DIR=kernel_device_modules-6.6
PROJECT=mgk_64_k66
MODE=user
BUILD_OBJ="$ROOT/out/obj"
DIST="$ROOT/out/dist"
KLEAF_OUT="$SOURCE_ROOT/out/target/product/a14xm/obj/KLEAF_OBJ"
KLEAF_DIST="$KLEAF_OUT/dist"
BUILD_CONFIG_REL="../out/target/product/a14xm/obj/KERNEL_OBJ/build.config"
BUILD_CONFIG_OVERLAY_NAME="copilot-release-identity.build.config"
BUILD_CONFIG_OVERLAY_REL="$DEVICE_MODULES_DIR/kernel/configs/$BUILD_CONFIG_OVERLAY_NAME"
BUILD_CONFIG_OVERLAY="$SOURCE_ROOT/kernel/$BUILD_CONFIG_OVERLAY_REL"
DM_DIR="$SOURCE_ROOT/kernel/$DEVICE_MODULES_DIR"
MGK_RULES="$SOURCE_ROOT/kernel/build/bazel_mgk_rules/mgk.bzl"

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

[[ -s "$DM_DIR/kernel/configs/$OVERLAY" ]] || die "Missing root configuration overlay: $OVERLAY"
[[ -s "$MANAGER_KERNEL_DIR/Kbuild" ]] || die "Missing manager Kbuild: $MANAGER_KERNEL_DIR/Kbuild"
[[ -x "$SOURCE_ROOT/kernel/tools/bazel" ]] || die "Samsung KLEAF Bazel launcher is missing"
[[ -f "$DM_DIR/scripts/gen_build_config.py" ]] || die "KLEAF build-config generator is missing"
[[ -f "$DM_DIR/fake_manifest.xml" ]] || die "KLEAF workspace manifest is missing"
[[ -f "$SOURCE_ROOT/kernel/build/kernel/kleaf/workspace_status_stamp.py" ]] ||
    die "KLEAF workspace status script is missing"
[[ -f "$MGK_RULES" ]] || die "Samsung KLEAF module rules are missing"

mkdir -p "$ROOT/out" "$BUILD_OBJ" "$DIST"
BACKUP_DIR="$(mktemp -d "$ROOT/out/kleaf-source-backup.XXXXXX")"
declare -a RESTORE_PATHS=()
declare -A RESTORE_EXISTED=()

backup_source_path() {
    local path="$1"
    RESTORE_PATHS+=("$path")
    if [[ -e "$path" || -L "$path" ]]; then
        RESTORE_EXISTED["$path"]=1
        cp -a "$path" "$BACKUP_DIR/${#RESTORE_PATHS[@]}"
    else
        RESTORE_EXISTED["$path"]=0
    fi
}

restore_source_paths() {
    local index=0 path
    for path in "${RESTORE_PATHS[@]}"; do
        ((index += 1))
        if [[ "${RESTORE_EXISTED[$path]}" == 1 ]]; then
            mkdir -p "$(dirname "$path")"
            cp -a "$BACKUP_DIR/$index" "$path"
        else
            rm -f "$path"
        fi
    done
    rm -rf "$BACKUP_DIR"
}
trap restore_source_paths EXIT

backup_source_path "$MGK_RULES"
backup_source_path "$BUILD_CONFIG_OVERLAY"
backup_source_path "$DM_DIR/kernel/kleaf/mgk_64.bzl"
backup_source_path "$SOURCE_ROOT/kernel-6.6/modules.bzl"
backup_source_path "$SOURCE_ROOT/kernel/build/kernel/kleaf/platforms/libc/BUILD.bazel"

omit_builtin_zram_modules() {
    local device_modules="$DM_DIR/kernel/kleaf/mgk_64.bzl"
    local gki_modules="$SOURCE_ROOT/kernel-6.6/modules.bzl"
    [[ -s "$device_modules" && -s "$gki_modules" ]] ||
        die "KLEAF module lists needed for built-in ZRAM are missing"

    python3 - "$device_modules" "$gki_modules" <<'PY'
from pathlib import Path
import re
import sys

def remove_outputs(path, anchor, entries, marker):
    text = path.read_text()
    if text.count(anchor) != 1:
        raise SystemExit(f"Unexpected KLEAF module-list structure in {path}")
    start = text.index(anchor)
    end = text.index("\n]", start) + 2
    block = text[start:end]
    if marker in block:
        if any(f'"{entry}"' in block for entry in entries):
            raise SystemExit(f"Built-in ZRAM marker conflicts with outputs in {path}")
        return
    for entry in entries:
        block, count = re.subn(
            rf'^[ \t]*"{re.escape(entry)}",?[ \t]*\n',
            "",
            block,
            flags=re.MULTILINE,
        )
        if count != 1:
            raise SystemExit(f"Expected one {entry} entry in {path}, found {count}")
    path.write_text(text[:start] + marker + "\n" + block + text[end:])

remove_outputs(
    Path(sys.argv[1]),
    "mtk_device_modules = [",
    ("drivers/mm/zsmalloc.ko", "drivers/block/zram/zram.ko"),
    "# BUILT-IN ZRAM/ZSMALLOC are supplied by vmlinux, not module staging.",
)
remove_outputs(
    Path(sys.argv[2]),
    "_COMMON_GKI_MODULES_LIST = [",
    ("drivers/block/zram/zram.ko", "mm/zsmalloc.ko"),
    "# BUILT-IN ZRAM/ZSMALLOC are supplied by vmlinux, not module staging.",
)
PY
}

inject_manager_make_arguments() {
    python3 "$ROOT/scripts/inject_kleaf_manager.py" \
        "$MGK_RULES" "$MANAGER_KERNEL_DIR" "$MANAGER_VERSION" \
        "${KLEAF_KSU_GIT_VERSION:-}" "${KLEAF_KSU_GIT_TAG:-}" \
        "${KLEAF_KSU_VERSION_FULL:-}" "${KLEAF_KSU_EXPECTED_SIZE2:-}" \
        "${KLEAF_KSU_EXPECTED_HASH2:-}" "${KLEAF_KSU_SECOND_SIGNATURE_RELEASE:-}" \
        "${KLEAF_KSU_MANAGER_PACKAGE:-}"
}

printf 'KLEAF target: Samsung Galaxy A14 5G SM-A146P (a14xm / MT6833), kernel 6.6.127\n'
printf 'Root manager: %s, kernel source: %s, version code: %s\n' \
    "$ROOT_FLAVOR" "$MANAGER_KERNEL_DIR" "$MANAGER_VERSION"
printf 'KLEAF config overlays: mt6833_overlay.config S96901AA1.config S96901AA1_debug.config %s\n' \
    "$OVERLAY"

omit_builtin_zram_modules
printf 'BRANCH=majesty\n' > "$BUILD_CONFIG_OVERLAY"
inject_manager_make_arguments

(
    cd "$SOURCE_ROOT/kernel"
    python3 "$DEVICE_MODULES_DIR/scripts/gen_build_config.py" \
        --kernel-defconfig mediatek-bazel_defconfig \
        --kernel-defconfig-overlays \
        "mt6833_overlay.config S96901AA1.config S96901AA1_debug.config $OVERLAY" \
        --kernel-build-config-overlays "$BUILD_CONFIG_OVERLAY_REL" \
        -m "$MODE" -o "$BUILD_CONFIG_REL"
)

export DEVICE_MODULES_DIR
export BUILD_CONFIG="$BUILD_CONFIG_REL"
export OUT_DIR="../out/target/product/a14xm/obj/KLEAF_OBJ"
export DIST_DIR="$OUT_DIR/dist"
export DEFCONFIG_OVERLAYS="mt6833_overlay.config S96901AA1.config S96901AA1_debug.config $OVERLAY"
export PROJECT MODE
export KERNEL_VERSION=6.6.127

NATIVE_KLEAF_ARGS="${SANDBOX_ARGS:-}"
NATIVE_KLEAF_ARGS="${NATIVE_KLEAF_ARGS:+$NATIVE_KLEAF_ARGS }--repository_cache=$ROOT/out/bazel-repository-cache"
NATIVE_KLEAF_ARGS="${NATIVE_KLEAF_ARGS:+$NATIVE_KLEAF_ARGS }--jobs=${KLEAF_JOBS:-$(nproc)}"
NATIVE_KLEAF_ARGS="${NATIVE_KLEAF_ARGS:+$NATIVE_KLEAF_ARGS }--nokleaf_localversion"
rm -rf "$KLEAF_DIST"
mkdir -p "$KLEAF_DIST"

printf 'Compiling with Samsung KLEAF; build log: %s/kleaf-build.log\n' "$DIST"
(
    cd "$SOURCE_ROOT/kernel"
    SANDBOX=1 SANDBOX_ARGS="$NATIVE_KLEAF_ARGS" "$DEVICE_MODULES_DIR/build.sh"
) 2>&1 | tee "$DIST/kleaf-build.log"

[[ -d "$KLEAF_DIST" ]] || die "KLEAF dist output is missing"
CONFIG_FILE="$KLEAF_DIST/.config"
if [[ ! -s "$CONFIG_FILE" ]]; then
    CONFIG_FILE="$(find -L "$KLEAF_DIST" -type f -name .config -print -quit)"
fi
[[ -n "$CONFIG_FILE" && -s "$CONFIG_FILE" ]] || die "KLEAF did not produce .config"
cp "$CONFIG_FILE" "$BUILD_OBJ/.config"
cp "$CONFIG_FILE" "$DIST/kernel.config"

IMAGE_FILE="$KLEAF_DIST/Image"
if [[ -s "$IMAGE_FILE" ]]; then
    cp "$IMAGE_FILE" "$DIST/Image"
else
    IMAGE_FILE="$(find -L "$KLEAF_DIST" -type f \( -name Image.lz4 -o -name Image.gz \) -print -quit)"
    [[ -n "$IMAGE_FILE" ]] || die "KLEAF did not produce a kernel Image"
    case "$IMAGE_FILE" in
        *.lz4) lz4 -d -f "$IMAGE_FILE" "$DIST/Image" ;;
        *.gz) gzip -dc "$IMAGE_FILE" > "$DIST/Image" ;;
    esac
fi

for image in Image.gz Image.lz4; do
    image_path="$(find -L "$KLEAF_DIST" -type f -name "$image" -print -quit)"
    [[ -z "$image_path" ]] || cp "$image_path" "$DIST/$image"
done

RELEASE_FILE="$(find -L "$KLEAF_OUT" -type f -path '*/include/config/kernel.release' -print -quit)"
[[ -s "$RELEASE_FILE" ]] || die "KLEAF did not produce kernel.release"
cp "$RELEASE_FILE" "$DIST/kernel.release"
SYSTEM_MAP="$(find -L "$KLEAF_DIST" -type f -name System.map -print -quit)"
[[ -z "$SYSTEM_MAP" ]] || cp "$SYSTEM_MAP" "$DIST/System.map"
VMLINUX="$(find -L "$KLEAF_OUT" -type f -name vmlinux -print -quit)"
[[ -s "$VMLINUX" ]] || die "KLEAF did not retain the linked vmlinux"

[[ -s "$DIST/Image" && -s "$DIST/kernel.config" && -s "$DIST/kernel.release" ]] ||
    die "KLEAF artifacts are incomplete"
printf 'KLEAF artifacts normalized into %s\n' "$DIST"
