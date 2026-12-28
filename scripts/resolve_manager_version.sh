#!/usr/bin/env bash
set -euo pipefail

SOURCE_DIR="${1:?Usage: $0 <root-flavor> <manager-source>}"
FLAVOR="${2:?Missing root flavor}"
[[ -d "$SOURCE_DIR/.git" || -f "$SOURCE_DIR/.git" ]] || {
    echo "ERROR: Manager checkout has no Git metadata: $SOURCE_DIR" >&2
    exit 1
}

commit="$(git -C "$SOURCE_DIR" rev-parse HEAD)"
version_name="$(git -C "$SOURCE_DIR" describe --tags --always)"
git_version=""
git_tag=""
version_full=""

case "$FLAVOR" in
    next)
        manager_build="$SOURCE_DIR/manager/build.gradle.kts"
        [[ -f "$manager_build" ]] || {
            echo "ERROR: KernelSU-Next manager version source is missing." >&2
            exit 1
        }
        grep -Fq 'return major * 30000 + commitCount' "$manager_build" || {
            echo "ERROR: KernelSU-Next manager version formula changed." >&2
            exit 1
        }
        branch="$(git -C "$SOURCE_DIR" branch --show-current)"
        base_branch="${branch%%-*}"
        git -C "$SOURCE_DIR" fetch --quiet --force origin \
            "+refs/heads/$base_branch:refs/remotes/origin/$base_branch"
        base_commit="$(
            git -C "$SOURCE_DIR" merge-base HEAD "refs/remotes/origin/$base_branch" 2>/dev/null ||
            git -C "$SOURCE_DIR" merge-base HEAD refs/remotes/origin/main 2>/dev/null ||
            git -C "$SOURCE_DIR" rev-parse HEAD
        )"
        git_version="$(git -C "$SOURCE_DIR" rev-list --count "$base_commit")"
        git_tag="$(git -C "$SOURCE_DIR" describe --tags --abbrev=0 "$base_commit")"
        version=$((30000 + git_version))
        version_full="$git_tag"
        ;;
    finasu)
        count="$(git -C "$SOURCE_DIR" rev-list --count HEAD)"
        tag="$(git -C "$SOURCE_DIR" describe --tags --abbrev=0 HEAD)"
        git_version="$count"
        git_tag="${tag#v}"
        short_commit="$(git -C "$SOURCE_DIR" rev-parse --short=8 HEAD)"
        branch="$(git -C "$SOURCE_DIR" branch --show-current)"
        version=$((30000 + count))
        version_full="v${git_tag}-${short_commit}@${branch:-DETACHED}"
        ;;
    sukisu)
        version_file="$SOURCE_DIR/kernel/kbuild-config/version.mk"
        [[ -f "$version_file" ]] || {
            echo "ERROR: SukiSU version configuration is missing." >&2
            exit 1
        }
        base="$(sed -nE 's/^[[:space:]]*VERSION_BASE[[:space:]]*:?=[[:space:]]*([0-9]+).*$/\1/p' "$version_file" | head -n1)"
        offset="$(sed -nE 's/^[[:space:]]*VERSION_OFFSET[[:space:]]*:?=[[:space:]]*(-?[0-9]+).*$/\1/p' "$version_file" | head -n1)"
        branch="$(sed -nE 's/^[[:space:]]*REPO_BRANCH[[:space:]]*:?=[[:space:]]*([A-Za-z0-9._/-]+).*$/\1/p' "$version_file" | head -n1)"
        grep -Eq 'KSU_VERSION[[:space:]]*:?[[:space:]]*=.*VERSION_BASE.*LOCAL_COUNT.*VERSION_OFFSET' "$version_file" ||
            { echo "ERROR: SukiSU version formula changed." >&2; exit 1; }
        [[ "$base" =~ ^[0-9]+$ && "$offset" =~ ^-?[0-9]+$ && -n "$branch" ]] || {
            echo "ERROR: Cannot resolve SukiSU version inputs." >&2
            exit 1
        }
        git -C "$SOURCE_DIR" fetch --quiet --force origin \
            "+refs/heads/$branch:refs/remotes/origin/$branch"
        count="$(git -C "$SOURCE_DIR" rev-list --count "refs/remotes/origin/$branch")"
        version=$((base + count + offset))
        ;;
    kazesu)
        kbuild="$SOURCE_DIR/kernel/Kbuild"
        manager_build="$SOURCE_DIR/manager/build.gradle.kts"
        [[ -f "$kbuild" && -f "$manager_build" ]] || {
            echo "ERROR: KazeSU version source files are missing." >&2
            exit 1
        }
        base="$(sed -nE 's/^[[:space:]]*VERSION_BASE[[:space:]]*:?=[[:space:]]*([0-9]+).*$/\1/p' "$kbuild" | head -n1)"
        offset="$(sed -nE 's/^[[:space:]]*VERSION_OFFSET[[:space:]]*:?=[[:space:]]*([0-9]+).*$/\1/p' "$kbuild" | head -n1)"
        major="$(sed -nE 's/^[[:space:]]*val major = ([0-9]+).*$/\1/p' "$manager_build" | head -n1)"
        end="$(sed -nE 's/^[[:space:]]*val end = ([0-9]+).*$/\1/p' "$manager_build" | head -n1)"
        grep -Fq 'return major * 10000 + commitCount + end' "$manager_build" ||
            { echo "ERROR: KazeSU manager version formula changed." >&2; exit 1; }
        [[ "$base" =~ ^[0-9]+$ && "$offset" =~ ^[0-9]+$ &&
           "$major" =~ ^[0-9]+$ && "$end" =~ ^[0-9]+$ ]] || {
            echo "ERROR: Cannot resolve KazeSU version inputs." >&2
            exit 1
        }
        [[ "$base" -eq "$((major * 10000))" && "$offset" -eq "$end" ]] || {
            echo "ERROR: KazeSU kernel and manager version formulas disagree." >&2
            exit 1
        }
        count="$(git -C "$SOURCE_DIR" rev-list --count HEAD)"
        version=$((base + count + offset))
        ;;
    bakasu)
        count="$(git -C "$SOURCE_DIR" rev-list --count HEAD)"
        version=$((30000 + count + 700))
        ;;
    *)
        echo "ERROR: Unknown root flavor: $FLAVOR" >&2
        exit 1
        ;;
esac

[[ "$version" =~ ^[0-9]+$ ]] || {
    echo "ERROR: Resolved manager version is not numeric." >&2
    exit 1
}

printf 'ROOT_VERSION=%s\n' "$version"
printf 'ROOT_COMMIT=%s\n' "$commit"
printf 'ROOT_VERSION_NAME=%s\n' "$version_name"
printf 'ROOT_GIT_VERSION=%s\n' "$git_version"
printf 'ROOT_GIT_TAG=%s\n' "$git_tag"
printf 'ROOT_VERSION_FULL=%s\n' "$version_full"
