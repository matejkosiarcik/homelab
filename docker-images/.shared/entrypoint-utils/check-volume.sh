#!/bin/sh

check_volume_directory() {
    volume_access="${1}"
    volume_path="${2}"

    if [ ! -d "${volume_path}" ]; then
        printf 'Error: Volume directory does not exist: %s\n' "${volume_path}" >&2
        return 1
    fi

    # Create a temporary directory inside the mounted volume
    case "${volume_access}" in
    rw)
        if volume_probe="$(mktemp -d "${volume_path}/.homelab-write-check.XXXXXXXX" 2>'/dev/null')"; then
            rm -rf "${volume_probe}" || return 1
        else
            printf 'Error: Volume directory must be writable: %s\n' "${volume_path}" >&2
            return 1
        fi
        ;;
    ro)
        if volume_probe="$(mktemp -d "${volume_path}/.homelab-write-check.XXXXXXXX" 2>'/dev/null')"; then
            rm -rf "${volume_probe}" || return 1
            printf 'Error: Volume directory must not be writable: %s\n' "${volume_path}" >&2
            return 1
        fi
        ;;
    *)
        printf 'Error: Unknown volume access mode: %s\n' "${volume_access}" >&2
        return 1
        ;;
    esac
}

check_volume_file() {
    volume_access="${1}"
    volume_path="${2}"

    if [ ! -f "${volume_path}" ]; then
        printf 'Error: Volume file does not exist: %s\n' "${volume_path}" >&2
        return 1
    fi

    # Open the file in append mode without writing anything -> checks access without changing contents
    case "${volume_access}" in
    rw)
        if ! (true >>"${volume_path}") 2>'/dev/null'; then
            printf 'Error: Volume file must be writable: %s\n' "${volume_path}" >&2
            return 1
        fi
        ;;
    ro)
        if (true >>"${volume_path}") 2>'/dev/null'; then
            printf 'Error: Volume file must not be writable: %s\n' "${volume_path}" >&2
            return 1
        fi
        ;;
    *)
        printf 'Error: Unknown volume access mode: %s\n' "${volume_access}" >&2
        return 1
        ;;
    esac
}
