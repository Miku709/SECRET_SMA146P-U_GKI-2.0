#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KERNEL_DIR="$ROOT/kernel-6.6"
DM_DIR="$ROOT/kernel/kernel_device_modules-6.6"
OUT="$ROOT/out"
DIST="$OUT/dist"
KSU="${KSU:-next}"
DROIDSPACES_ENABLED="${DROIDSPACES_ENABLED:-true}"

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

[[ "$KSU" =~ ^(next|finasu|sukisu|kazesu|bakasu)$ ]] ||
    die "KSU must be next, finasu, sukisu, kazesu, or bakasu"
[[ "$DROIDSPACES_ENABLED" == true || "$DROIDSPACES_ENABLED" == false ]] ||
    die "DROIDSPACES_ENABLED must be true or false"
[[ -s "$KERNEL_DIR/Makefile" && -d "$DM_DIR" ]] ||
    die "The checked-in kernel and device-module sources are incomplete"
grep -Fxq 'VERSION = 6' "$KERNEL_DIR/Makefile" &&
    grep -Fxq 'PATCHLEVEL = 6' "$KERNEL_DIR/Makefile" &&
    grep -Fxq 'SUBLEVEL = 127' "$KERNEL_DIR/Makefile" ||
    die "This workflow expects the checked-in Samsung kernel 6.6.127 source"

case "$KSU" in
    next)
        REPOSITORY=https://github.com/pershoot/KernelSU-Next.git
        BRANCH=dev-susfs
        MANAGER_DIRNAME=KernelSU-Next
        CONFIG_FRAGMENT="$ROOT/scripts/configs/next.config"
        ;;
    finasu)
        REPOSITORY=https://github.com/LyraVoid/FinaSU.git
        MANAGER_DIRNAME=FinaSU
        CONFIG_FRAGMENT="$ROOT/scripts/configs/finasu.config"
        ;;
    sukisu)
        REPOSITORY=https://git.nya.shirkneko.top:20003/shirkneko/SukiSU.git
        BRANCH=builtin
        MANAGER_DIRNAME=SukiSU-Nova
        CONFIG_FRAGMENT="$ROOT/scripts/configs/sukisu.config"
        ;;
    kazesu)
        REPOSITORY=https://github.com/KazeSU/KazeSU.git
        BRANCH=main
        MANAGER_DIRNAME=KernelSU
        CONFIG_FRAGMENT="$ROOT/scripts/configs/kazesu.config"
        ;;
    bakasu)
        REPOSITORY=https://github.com/Baka-SU/BakaSU.git
        BRANCH=main
        MANAGER_DIRNAME=BakaSU
        CONFIG_FRAGMENT="$ROOT/scripts/configs/bakasu.config"
        ;;
esac

case "$KSU" in
    next) LABEL=KernelSU-Next ;;
    finasu) LABEL=FinaSU ;;
    sukisu) LABEL=SukiSU-Nova ;;
    kazesu) LABEL=KazeSU ;;
    bakasu) LABEL=BakaSU ;;
esac

SOURCE_DIR="$KERNEL_DIR/$MANAGER_DIRNAME"
MANAGER_KERNEL_DIR="$SOURCE_DIR/kernel"
INTEGRATION="$KERNEL_DIR/drivers/kernelsu"
CONFIG_OVERLAY_NAME="copilot-$KSU-workflow.config"
CONFIG_OVERLAY="$DM_DIR/kernel/configs/$CONFIG_OVERLAY_NAME"
PATCH="$ROOT/scripts/patches/droidspaces-fix-sysvipc-kabi.patch"
DRIVER_MAKEFILE="$KERNEL_DIR/drivers/Makefile"
DRIVER_KCONFIG="$KERNEL_DIR/drivers/Kconfig"

mkdir -p "$OUT" "$DIST"
rm -rf "$DIST"
mkdir -p "$DIST"
BACKUP_DIR="$(mktemp -d "$OUT/root-integration-backup.XXXXXX")"
cp -a "$DRIVER_MAKEFILE" "$BACKUP_DIR/drivers.Makefile"
cp -a "$DRIVER_KCONFIG" "$BACKUP_DIR/drivers.Kconfig"
MANAGER_KBUILD_BACKUP=""
CONFIG_OVERLAY_CREATED=0
PATCH_APPLIED_BY_SCRIPT=0

cleanup() {
    local status=$?
    trap - EXIT
    cp -a "$BACKUP_DIR/drivers.Makefile" "$DRIVER_MAKEFILE"
    cp -a "$BACKUP_DIR/drivers.Kconfig" "$DRIVER_KCONFIG"
    [[ ! -L "$INTEGRATION" ]] || rm -f "$INTEGRATION"
    if [[ -n "$MANAGER_KBUILD_BACKUP" ]]; then
        cp -a "$MANAGER_KBUILD_BACKUP" "$MANAGER_KERNEL_DIR/Kbuild"
    fi
    if [[ "$CONFIG_OVERLAY_CREATED" == 1 ]]; then
        rm -f "$CONFIG_OVERLAY"
    fi
    if [[ "$PATCH_APPLIED_BY_SCRIPT" == 1 ]]; then
        git -C "$KERNEL_DIR" apply --unidiff-zero --reverse "$PATCH" ||
            printf 'WARNING: Could not reverse the temporary DroidSpaces source patch\n' >&2
    fi
    rm -rf "$BACKUP_DIR"
    exit "$status"
}
trap cleanup EXIT

prepare_checkout() {
    local source="$1" repository="$2" branch="${3:-}"
    if [[ ! -e "$source" ]]; then
        printf 'Cloning root manager source: %s\n' "$repository"
        git clone --quiet "$repository" "$source"
    elif [[ ! -d "$source/.git" && ! -f "$source/.git" ]]; then
        die "Refusing to overwrite a non-Git manager source path: $source"
    else
        [[ -z "$(git -C "$source" status --porcelain)" ]] ||
            die "Manager source has local changes; refusing to overwrite: $source"
        git -C "$source" remote set-url origin "$repository"
    fi
    git -C "$source" fetch --quiet --force --tags origin
    if [[ -n "$branch" ]]; then
        git -C "$source" fetch --quiet --force origin \
            "+refs/heads/$branch:refs/remotes/origin/$branch"
        git -C "$source" checkout --quiet -B "$branch" "refs/remotes/origin/$branch"
    fi
}

if [[ "$KSU" == finasu ]]; then
    prepare_checkout "$SOURCE_DIR" "$REPOSITORY"
    FINASU_TAG="$(
        git -C "$SOURCE_DIR" tag --list |
            grep -E '^v?[0-9]+(\.[0-9]+)*$' |
            sort -V |
            tail -n1
    )"
    [[ -n "$FINASU_TAG" ]] || die "No stable FinaSU release tag was found"
    git -C "$SOURCE_DIR" checkout --quiet "$FINASU_TAG"
else
    prepare_checkout "$SOURCE_DIR" "$REPOSITORY" "$BRANCH"
fi

[[ -f "$MANAGER_KERNEL_DIR/Kbuild" ]] ||
    die "$LABEL kernel/Kbuild is missing"

if [[ "$KSU" == finasu ]]; then
    [[ -f "$MANAGER_KERNEL_DIR/setup.sh" ]] ||
        die "FinaSU kernel/setup.sh is missing"
    printf 'Integrating FinaSU with its upstream kernel/setup.sh\n'
    (
        cd "$KERNEL_DIR"
        FINASU_DIR="$SOURCE_DIR" "$MANAGER_KERNEL_DIR/setup.sh" --dir "$SOURCE_DIR"
    )
else
    [[ ! -e "$INTEGRATION" && ! -L "$INTEGRATION" ]] ||
        die "Kernel manager integration path already exists: $INTEGRATION"
    relative_source="$(realpath --relative-to="$KERNEL_DIR/drivers" "$MANAGER_KERNEL_DIR")"
    ln -s "$relative_source" "$INTEGRATION"
    grep -Fq 'obj-$(CONFIG_KSU) += kernelsu/' "$DRIVER_MAKEFILE" ||
        printf 'obj-$(CONFIG_KSU) += kernelsu/\n' >> "$DRIVER_MAKEFILE"
    grep -Fq 'source "drivers/kernelsu/Kconfig"' "$DRIVER_KCONFIG" ||
        sed -i '/^endmenu/i source "drivers/kernelsu/Kconfig"' "$DRIVER_KCONFIG"
fi

[[ -L "$INTEGRATION" ]] || die "$LABEL integration did not create drivers/kernelsu"
[[ "$(realpath "$INTEGRATION")" == "$(realpath "$MANAGER_KERNEL_DIR")" ]] ||
    die "$LABEL integration link points to the wrong kernel source"

MANAGER_KBUILD_BACKUP="$BACKUP_DIR/manager.Kbuild"
cp -a "$MANAGER_KERNEL_DIR/Kbuild" "$MANAGER_KBUILD_BACKUP"
if [[ "$KSU" != bakasu ]]; then
    for include_root in \
        "$MANAGER_DIRNAME" \
        "$MANAGER_DIRNAME/kernel" \
        "$MANAGER_DIRNAME/kernel/include" \
        "$MANAGER_DIRNAME/include"; do
        include_line="subdir-ccflags-y += -I\$(srctree)/$include_root"
        grep -Fq "$include_line" "$MANAGER_KERNEL_DIR/Kbuild" ||
            printf '\n%s\n' "$include_line" >> "$MANAGER_KERNEL_DIR/Kbuild"
    done
fi

if [[ "$DROIDSPACES_ENABLED" == true ]]; then
    while IFS= read -r line; do
        [[ "$line" == CONFIG_*=* ]] || continue
        symbol="${line#CONFIG_}"
        symbol="${symbol%%=*}"
        if ! grep -R -q -E "^(menu)?config[[:space:]]+${symbol}([[:space:]]|$)" \
            --include='Kconfig*' "$KERNEL_DIR" "$DM_DIR"; then
            die "DroidSpaces CONFIG_${symbol} has no Kconfig definition in the selected source"
        fi
    done < "$ROOT/scripts/configs/droidspaces.config"

    printf 'Applying DroidSpaces SYSVIPC KABI compatibility patch\n'
    if git -C "$KERNEL_DIR" apply --unidiff-zero --check "$PATCH"; then
        git -C "$KERNEL_DIR" apply --unidiff-zero "$PATCH"
        PATCH_APPLIED_BY_SCRIPT=1
    elif git -C "$KERNEL_DIR" apply --unidiff-zero --reverse --check "$PATCH"; then
        printf 'DroidSpaces source patch is already applied\n'
    else
        die "DroidSpaces SYSVIPC KABI patch does not apply to kernel-6.6"
    fi
    grep -Fq 'ANDROID_KABI_USE(6, struct sysv_sem sysvsem);' \
        "$KERNEL_DIR/include/linux/sched.h" ||
        die "DroidSpaces source patch verification failed"
fi

[[ ! -e "$CONFIG_OVERLAY" ]] ||
    die "Refusing to overwrite existing generated config overlay: $CONFIG_OVERLAY"
CONFIG_OVERLAY_CREATED=1
{
    for fragment in "$ROOT/scripts/configs/common.config" "$CONFIG_FRAGMENT"; do
        [[ -s "$fragment" ]] || die "Required config fragment is missing: $fragment"
        printf '\n# Applied from %s\n' "${fragment#"$ROOT/"}"
        cat "$fragment"
    done
    if [[ "$DROIDSPACES_ENABLED" == true ]]; then
        fragment="$ROOT/scripts/configs/droidspaces.config"
        [[ -s "$fragment" ]] || die "DroidSpaces config fragment is missing"
        printf '\n# Applied from %s\n' "${fragment#"$ROOT/"}"
        cat "$fragment"
    fi
} > "$CONFIG_OVERLAY"

printf '\nConfiguration inputs selected for this build:\n'
printf '  Base defconfig: kernel-6.6/arch/arm64/configs/gki_defconfig\n'
printf '  Device overlays: mt6833_overlay.config S96901AA1.config S96901AA1_debug.config\n'
printf '  Root fragment: %s\n' "${CONFIG_FRAGMENT#"$ROOT/"}"
if [[ "$DROIDSPACES_ENABLED" == true ]]; then
    printf '  DroidSpaces fragment: scripts/configs/droidspaces.config\n'
else
    printf '  DroidSpaces: disabled\n'
fi
printf '  KLEAF overlay: %s\n' "$CONFIG_OVERLAY_NAME"
cat "$CONFIG_OVERLAY"

MANAGER_INFO="$(bash "$ROOT/scripts/resolve_manager_version.sh" "$SOURCE_DIR" "$KSU")"
KSU_VERSION=""
KSU_COMMIT=""
KLEAF_KSU_GIT_VERSION=""
KLEAF_KSU_GIT_TAG=""
KLEAF_KSU_VERSION_FULL=""
while IFS='=' read -r key value; do
    case "$key" in
        ROOT_VERSION) KSU_VERSION="$value" ;;
        ROOT_COMMIT) KSU_COMMIT="$value" ;;
        ROOT_GIT_VERSION) KLEAF_KSU_GIT_VERSION="$value" ;;
        ROOT_GIT_TAG) KLEAF_KSU_GIT_TAG="$value" ;;
        ROOT_VERSION_FULL) KLEAF_KSU_VERSION_FULL="$value" ;;
    esac
done <<< "$MANAGER_INFO"
[[ "$KSU_VERSION" =~ ^[0-9]+$ && "$KSU_COMMIT" =~ ^[0-9a-f]{40}$ ]] ||
    die "Could not resolve $LABEL source identity and version"

KLEAF_KSU_EXPECTED_SIZE2=""
KLEAF_KSU_EXPECTED_HASH2=""
KLEAF_KSU_SECOND_SIGNATURE_RELEASE=""
KLEAF_KSU_MANAGER_PACKAGE=""
if [[ "$KSU" == finasu ]]; then
    KLEAF_KSU_EXPECTED_SIZE2=0x02cc
    KLEAF_KSU_EXPECTED_HASH2=2d89b50aaf1db013c2b6738f973f48b62ea21a3a8d7216bfec3521065d448458
    KLEAF_KSU_SECOND_SIGNATURE_RELEASE=1
    KLEAF_KSU_MANAGER_PACKAGE=me.yuki.fina
fi

{
    printf 'Root flavor: %s\n' "$LABEL"
    printf 'Root source repository: %s\n' "$REPOSITORY"
    printf 'Root source branch/ref: %s\n' "$(git -C "$SOURCE_DIR" describe --tags --always)"
    printf 'Root source commit: %s\n' "$KSU_COMMIT"
    printf 'Root manager version: %s\n' "$KSU_VERSION"
    printf 'Kernel source version: 6.6.127\n'
    printf 'Device: Samsung Galaxy A14 5G SM-A146P (a14xm / MT6833)\n'
    printf 'DroidSpaces enabled: %s\n' "$DROIDSPACES_ENABLED"
    printf 'SUSFS and NoMount: not integrated\n'
} | tee "$DIST/build-manifest.txt"

KLEAF_KSU_SRC="$MANAGER_KERNEL_DIR" \
KLEAF_KSU_GIT_VERSION="$KLEAF_KSU_GIT_VERSION" \
KLEAF_KSU_GIT_TAG="$KLEAF_KSU_GIT_TAG" \
KLEAF_KSU_VERSION_FULL="$KLEAF_KSU_VERSION_FULL" \
KLEAF_KSU_EXPECTED_SIZE2="$KLEAF_KSU_EXPECTED_SIZE2" \
KLEAF_KSU_EXPECTED_HASH2="$KLEAF_KSU_EXPECTED_HASH2" \
KLEAF_KSU_SECOND_SIGNATURE_RELEASE="$KLEAF_KSU_SECOND_SIGNATURE_RELEASE" \
KLEAF_KSU_MANAGER_PACKAGE="$KLEAF_KSU_MANAGER_PACKAGE" \
    bash "$ROOT/scripts/build_samsung_kleaf.sh" \
        "$ROOT" "$KSU" "$MANAGER_KERNEL_DIR" "$KSU_VERSION" "$CONFIG_OVERLAY_NAME" \
        2>&1 | tee "$DIST/build.log"

KERNEL_DIR="$KERNEL_DIR" \
    bash "$ROOT/scripts/check_kernel_config.sh" \
        "$DIST/kernel.config" "$KSU" "$DROIDSPACES_ENABLED" \
        | tee "$DIST/config-audit.txt"

VMLINUX="$(find -L "$ROOT/out/target/product/a14xm/obj/KLEAF_OBJ" \
    -type f -name vmlinux -print -quit)"
[[ -s "$DIST/System.map" && -s "$VMLINUX" ]] ||
    die "KLEAF did not provide the linked kernel and System.map for root validation"
grep -Eq '[[:space:]][tT][[:space:]]kernelsu_init$' "$DIST/System.map" ||
    die "$LABEL kernel has no kernelsu_init in System.map"
grep -Eq '[[:space:]][bBdDgGrR][[:space:]]ksu_cred$' "$DIST/System.map" ||
    die "$LABEL kernel has no ksu_cred in System.map"
nm -A --defined-only "$VMLINUX" |
    awk '$NF == "kernelsu_init" { found = 1 } END { exit !found }' ||
    die "$LABEL vmlinux has no defined kernelsu_init"
nm -A --defined-only "$VMLINUX" |
    awk '$NF == "ksu_cred" { found = 1 } END { exit !found }' ||
    die "$LABEL vmlinux has no defined ksu_cred"
[[ "$(git -C "$SOURCE_DIR" rev-parse HEAD)" == "$KSU_COMMIT" ]] ||
    die "$LABEL manager source changed during compilation"

bash "$ROOT/scripts/package_kernel.sh" "$KSU" "$KSU_COMMIT"
printf 'Build and artifact verification completed for %s.\n' "$LABEL"
