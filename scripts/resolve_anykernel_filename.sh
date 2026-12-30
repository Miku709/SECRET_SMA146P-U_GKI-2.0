
#!/usr/bin/env bash
set -euo pipefail

ROOT_LABEL="${1:?Missing root label}"
ROOT_VERSION="${2:?Missing root version}"
KERNEL_RELEASE="${3:?Missing kernel release}"
SUSFS_ENABLED="${4:-true}"
NOMOUNT_ENABLED="${5:-true}"

# Validate kernel release
case "$KERNEL_RELEASE" in
    6.6.127|6.6.127-*)
        KERNEL_VERSION="6.6.127"
        ;;
    *)
        echo "Unexpected kernel release: $KERNEL_RELEASE" >&2
        exit 1
        ;;
esac

# Validate feature flags
case "$SUSFS_ENABLED" in
    true|false) ;;
    *) echo "Invalid SUSFS state: $SUSFS_ENABLED" >&2; exit 1 ;;
esac

case "$NOMOUNT_ENABLED" in
    true|false) ;;
    *) echo "Invalid NoMount state: $NOMOUNT_ENABLED" >&2; exit 1 ;;
esac

# Build package filename
case "$ROOT_LABEL" in
    SUKISU|KSUN|FINASU|BAKASU)
        FEATURES="BUILT-IN"

        if [[ "$SUSFS_ENABLED" == "true" ]]; then
            FEATURES="${FEATURES}-SUSFS"
        fi

        if [[ "$NOMOUNT_ENABLED" == "true" ]]; then
            FEATURES="${FEATURES}-NOMOUNT"
        fi

        FILENAME="MIKU-SM-A146P-${ROOT_LABEL}${ROOT_VERSION}-${FEATURES}-${KERNEL_VERSION}.zip"
        ;;

    KAZESU)
        FEATURES="BUILT-IN"

        if [[ "$NOMOUNT_ENABLED" == "true" ]]; then
            FEATURES="${FEATURES}-NOMOUNT"
        fi

        FILENAME="MIKU-SM-A146P-KAZESU${ROOT_VERSION}-${FEATURES}-${KERNEL_VERSION}.zip"
        ;;

    *)
        echo "Unsupported root label: $ROOT_LABEL" >&2
        exit 1
        ;;
esac

printf '%s\n' "$FILENAME"
