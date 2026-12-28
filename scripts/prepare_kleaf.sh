#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCE_ROOT="$ROOT"
KERNEL_ROOT="$SOURCE_ROOT/kernel"
OUT="$ROOT/out"
CLANG_VERSION=r510928
CLANG_METADATA_REVISION=921f6da692b1ffc96a0daa7e741373f0089d40b0
BAZEL_REVISION=5c92123af5646d469fc53ef61994f5bca0306f66
BAZEL_NAME=bazel_nojdk-1e02f45c81bdf4ff68eb69e6ae834e56aeabcf5b-linux-x86_64
mkdir -p "$OUT"

die() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

fetch_project() {
    local path url revision repo_root attempt existed
    path="$(realpath -m "$1")"
    url="$2"
    revision="$3"
    existed=0
    [[ ! -e "$path" ]] || existed=1
    mkdir -p "$path"
    repo_root="$(git -C "$path" rev-parse --show-toplevel 2>/dev/null || true)"

    if [[ "$repo_root" == "$path" ]]; then
        [[ -z "$(git -C "$path" status --porcelain)" ]] ||
            die "KLEAF dependency checkout has local changes: $path"
        if git -C "$path" remote get-url origin >/dev/null 2>&1; then
            git -C "$path" remote set-url origin "$url"
        else
            git -C "$path" remote add origin "$url"
        fi
        if [[ "$revision" =~ ^[0-9a-f]{40}$ ]] &&
            [[ "$(git -C "$path" rev-parse HEAD 2>/dev/null || true)" == "$revision" ]]; then
            printf 'KLEAF dependency cache hit: %s (%s)\n' "$path" "$revision"
            return
        fi
    else
        if [[ "$existed" == 1 && -n "$(find "$path" -mindepth 1 -maxdepth 1 -print -quit)" ]]; then
            die "Refusing to replace non-Git KLEAF dependency directory: $path"
        fi
        git -C "$path" init --quiet
        git -C "$path" remote add origin "$url"
    fi

    attempt=1
    until git -C "$path" fetch --depth=1 origin "$revision"; do
        if (( attempt >= 3 )); then
            die "Failed to fetch $revision from $url after $attempt attempts"
        fi
        printf 'Retrying KLEAF dependency fetch (%s/3): %s\n' "$attempt" "$path" >&2
        sleep "$((attempt * 5))"
        ((attempt += 1))
    done
    git -C "$path" checkout --force --detach FETCH_HEAD
}

download() {
    curl --fail --location --retry 5 --retry-delay 5 --retry-all-errors "$@"
}

printf 'Preparing pinned Samsung KLEAF dependencies for SM-A146P (6.6.127)\n'

fetch_project "$KERNEL_ROOT/prebuilts/build-tools" \
    https://android.googlesource.com/platform/prebuilts/build-tools \
    d91d878ca61f179f08161888beab574aa38bcddd
fetch_project "$KERNEL_ROOT/prebuilts/kernel-build-tools" \
    https://android.googlesource.com/kernel/prebuilts/build-tools \
    2d1afffbc5cb8b2f288fece6cfe8f770f0c8914d

BAZEL_SOURCE_DIR="$KERNEL_ROOT/prebuilts/bazel/linux-x86_64"
BAZEL_BINARY="$BAZEL_SOURCE_DIR/$BAZEL_NAME"
BAZEL_SOURCE="$BAZEL_SOURCE_DIR/bazel"
BAZEL_LINK="$KERNEL_ROOT/prebuilts/kernel-build-tools/bazel/linux-x86_64/bazel"
if [[ ! -s "$BAZEL_BINARY" ]]; then
    mkdir -p "$BAZEL_SOURCE_DIR"
    download -o "$OUT/bazel-prebuilt.base64" \
        "https://android.googlesource.com/platform/prebuilts/bazel/linux-x86_64/+/$BAZEL_REVISION/$BAZEL_NAME?format=TEXT"
    base64 --decode "$OUT/bazel-prebuilt.base64" > "$BAZEL_BINARY"
    rm "$OUT/bazel-prebuilt.base64"
fi
chmod 0755 "$BAZEL_BINARY"
if [[ -e "$BAZEL_SOURCE" && ! -L "$BAZEL_SOURCE" ]]; then
    die "Refusing to replace non-symlink Bazel path: $BAZEL_SOURCE"
fi
ln -sfn "$BAZEL_NAME" "$BAZEL_SOURCE"
mkdir -p "$(dirname "$BAZEL_LINK")"
if [[ -e "$BAZEL_LINK" && ! -L "$BAZEL_LINK" ]]; then
    die "Refusing to replace non-symlink Bazel launcher: $BAZEL_LINK"
fi
ln -sfn ../../../../prebuilts/bazel/linux-x86_64/bazel "$BAZEL_LINK"

CLANG_ROOT="$KERNEL_ROOT/prebuilts/clang/host/linux-x86"
CLANG_METADATA="$CLANG_ROOT/kleaf/clang_toolchain_repository.bzl"
if [[ ! -f "$CLANG_METADATA" ]]; then
    mkdir -p "$CLANG_ROOT/kleaf"
    download -o "$OUT/clang-kleaf-metadata.tar.gz" \
        "https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/$CLANG_METADATA_REVISION/kleaf.tar.gz"
    tar -xzf "$OUT/clang-kleaf-metadata.tar.gz" -C "$CLANG_ROOT/kleaf"
    rm "$OUT/clang-kleaf-metadata.tar.gz"
fi

CLANG_PACKAGE="$CLANG_ROOT/clang-$CLANG_VERSION"
if [[ ! -x "$CLANG_PACKAGE/bin/llvm-strings" ]]; then
    mkdir -p "$CLANG_PACKAGE"
    download -o "$OUT/clang-$CLANG_VERSION.tar.gz" \
        "https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/$CLANG_METADATA_REVISION/clang-$CLANG_VERSION.tar.gz"
    tar -xzf "$OUT/clang-$CLANG_VERSION.tar.gz" -C "$CLANG_PACKAGE"
    rm "$OUT/clang-$CLANG_VERSION.tar.gz"
fi
[[ -x "$CLANG_PACKAGE/bin/llvm-strings" ]] || die "KLEAF Clang package is incomplete"

fetch_project "$KERNEL_ROOT/prebuilts/jdk/jdk11" \
    https://android.googlesource.com/platform/prebuilts/jdk/jdk11 \
    559b6c1784e6f579a2212eed78bd053474005fe1
fetch_project "$SOURCE_ROOT/build/bazel_common_rules" \
    https://android.googlesource.com/platform/build/bazel_common_rules \
    main-kernel-build-2024
fetch_project "$KERNEL_ROOT/prebuilts/ndk-r26" \
    https://android.googlesource.com/toolchain/prebuilts/ndk/r26 \
    main-kernel-build-2024
fetch_project "$KERNEL_ROOT/prebuilts/clang-tools" \
    https://android.googlesource.com/platform/prebuilts/clang-tools \
    main-kernel-build-2024
fetch_project "$KERNEL_ROOT/prebuilts/rust" \
    https://android.googlesource.com/platform/prebuilts/rust \
    main-kernel-build-2024
fetch_project "$KERNEL_ROOT/prebuilts/gcc/linux-x86/host/x86_64-linux-glibc2.17-4.8" \
    https://android.googlesource.com/platform/prebuilts/gcc/linux-x86/host/x86_64-linux-glibc2.17-4.8 \
    aea623839d924ad9457443695cc0db1bb898f002

KLEAF_BUILD_REVISION=9ba1a0330fcf4b05096379b4578a9b5c9e52a06a
fetch_project "$OUT/kleaf-kernel-build" \
    https://android.googlesource.com/kernel/build "$KLEAF_BUILD_REVISION"
git -C "$OUT/kleaf-kernel-build" show \
    "$KLEAF_BUILD_REVISION:kleaf/platforms/libc/BUILD.bazel" \
    > "$OUT/kleaf-libc.BUILD.bazel"
LIBC_BUILD="$KERNEL_ROOT/build/kernel/kleaf/platforms/libc/BUILD.bazel"
if [[ -e "$LIBC_BUILD" ]]; then
    cmp -s "$OUT/kleaf-libc.BUILD.bazel" "$LIBC_BUILD" ||
        die "KLEAF libc BUILD file exists with different contents: $LIBC_BUILD"
else
    install -D "$OUT/kleaf-libc.BUILD.bazel" "$LIBC_BUILD"
fi

fetch_project "$SOURCE_ROOT/external/bazel-skylib" \
    https://android.googlesource.com/platform/external/bazel-skylib \
    2e592d3431c684627439f6a7187b7f8b6e10d673
fetch_project "$SOURCE_ROOT/external/bazelbuild-rules_license" \
    https://android.googlesource.com/platform/external/bazelbuild-rules_license \
    f578df4fd057ffe2023728444759535685631548
fetch_project "$SOURCE_ROOT/external/bazelbuild-rules_python" \
    https://android.googlesource.com/platform/external/bazelbuild-rules_python \
    3ce389b00f1fcc8543501959403df8e761093465
fetch_project "$SOURCE_ROOT/external/bazelbuild-rules_rust" \
    https://android.googlesource.com/platform/external/bazelbuild-rules_rust \
    829e53ea17768f68c7cc8a6b7574ff151e0d9b45
fetch_project "$SOURCE_ROOT/external/bazelbuild-rules_cc" \
    https://android.googlesource.com/platform/external/bazelbuild-rules_cc \
    main-kernel-build-2024
fetch_project "$SOURCE_ROOT/external/bazelbuild-rules_pkg" \
    https://android.googlesource.com/platform/external/bazelbuild-rules_pkg \
    main-kernel-build-2024
fetch_project "$SOURCE_ROOT/external/python/absl-py" \
    https://android.googlesource.com/platform/external/python/absl-py \
    main-kernel-build-2024
fetch_project "$SOURCE_ROOT/external/libcap" \
    https://android.googlesource.com/platform/external/libcap \
    main-kernel-build-2024
fetch_project "$SOURCE_ROOT/external/libcap-ng" \
    https://android.googlesource.com/platform/external/libcap-ng \
    main-kernel-build-2024
fetch_project "$KERNEL_ROOT/external/zopfli" \
    https://android.googlesource.com/platform/external/zopfli \
    main-kernel-build-2024
fetch_project "$KERNEL_ROOT/external/pigz" \
    https://android.googlesource.com/platform/external/pigz \
    main-kernel-build-2024

for dependency in \
    "$SOURCE_ROOT/build/bazel_common_rules/rules" \
    "$SOURCE_ROOT/external/bazel-skylib" \
    "$SOURCE_ROOT/external/bazelbuild-rules_license" \
    "$SOURCE_ROOT/external/bazelbuild-rules_python" \
    "$SOURCE_ROOT/external/bazelbuild-rules_rust" \
    "$SOURCE_ROOT/external/bazelbuild-rules_cc" \
    "$SOURCE_ROOT/external/bazelbuild-rules_pkg" \
    "$SOURCE_ROOT/external/python/absl-py" \
    "$SOURCE_ROOT/external/libcap" \
    "$SOURCE_ROOT/external/libcap-ng" \
    "$KERNEL_ROOT/external/zopfli" "$KERNEL_ROOT/external/pigz"; do
    [[ -e "$dependency" ]] || die "KLEAF dependency is not available: $dependency"
done

PYTHON3="$KERNEL_ROOT/prebuilts/build-tools/path/linux-x86/python3"
if [[ ! -x "$PYTHON3" ]]; then
    PYTHON3_TARGET="$KERNEL_ROOT/prebuilts/build-tools/linux-x86/bin/py3-cmd"
    mkdir -p "$(dirname "$PYTHON3")"
    if [[ -f "$PYTHON3_TARGET" ]]; then
        install -m 0755 "$PYTHON3_TARGET" "$PYTHON3"
    else
        install -m 0755 "$(command -v python3)" "$PYTHON3"
    fi
fi

[[ -x "$PYTHON3" && -x "$BAZEL_BINARY" && -x "$BAZEL_LINK" ]] ||
    die "A required KLEAF Python or Bazel executable is missing"
[[ -f "$CLANG_METADATA" ]] || die "KLEAF Clang metadata is missing"
"$PYTHON3" --version
"$BAZEL_LINK" --version
printf 'KLEAF dependencies ready. Clang: %s\n' "$CLANG_VERSION"
