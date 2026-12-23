#!/bin/sh
set -euf

# Prefer GNU sed when it is installed with a separate executable name
if command -v gsed >'/dev/null' 2>&1; then
    sed() {
        command gsed "$@"
    }
fi

# Define portable datetime format
date_supports_milliseconds="$(date '+%3N')"
case "${date_supports_milliseconds}" in
[0-9][0-9][0-9]) milliseconds_format="%3N" ;;
*) milliseconds_format="000" ;;
esac
datetime_format="+%Y-%m-%dT%H:%M:%S.${milliseconds_format}Z"

log() {
    # $1 - log level
    # $2+ - message

    log_level="${1}"
    shift
    log_timestamp="$(date -u "${datetime_format}")"
    printf '%s\n' "${*}" | while IFS= read -r log_message; do
        printf '%s [%s]: %s\n' "${log_timestamp}" "${log_level}" "${log_message}"
    done >&2
}

repository_dir="$(git rev-parse --show-toplevel 2>'/dev/null')"
cd "${repository_dir}/docker-images"

find '.' -type d -mindepth 2 -maxdepth 2 | while IFS= read -r dir; do
    if [ ! -f "${dir}/Dockerfile" ]; then
        continue
    fi
    case "${dir}" in
    ./.components/*) continue ;;
    *) ;;
    esac
    docker_image_name="$(printf '%s' "${dir}" | sed --regexp-extended 's~^./~~;s~/~--~g')"
    log INFO "$(printf 'Building %s as %s' "${dir}" "${docker_image_name}")"
    sh "${repository_dir}/utils/others/build-image.sh" "docker-images/${dir#./}" "${docker_image_name}:nightly"
done
