#!/bin/sh
set -euf

if [ "${#}" -lt 2 ] || [ "${#}" -gt 3 ]; then
    printf 'Usage: %s IMAGE_DIRECTORY TAG [PLATFORM]\n' "${0}" >&2
    exit 1
fi

HOMELAB_REPO_ROOT="$(git rev-parse --show-toplevel)"
export HOMELAB_REPO_ROOT
image_directory="${1}"
image_tag="${2}"
image_platform="${3:-}"
set -- docker buildx bake \
    --file "${HOMELAB_REPO_ROOT}/docker-images/.components/docker-bake.hcl" \
    --file "${HOMELAB_REPO_ROOT}/utils/others/docker-bake.hcl" \
    --set "image.dockerfile=${image_directory}/Dockerfile" \
    --set "image.tags=${image_tag}" \
    --set 'image.output=type=docker' \
    --allow "fs.read=${HOMELAB_REPO_ROOT}" \
    image

if [ -n "${image_platform}" ]; then
    set -- "${@}" --set "image.platform=${image_platform}"
fi

exec "${@}"
