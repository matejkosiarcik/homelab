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
case "${image_directory}" in
/*) image_context="${image_directory}" ;;
*) image_context="${HOMELAB_REPO_ROOT}/${image_directory}" ;;
esac
image_dockerfile='Dockerfile'
case "${image_context}" in
"${HOMELAB_REPO_ROOT}/docker-images/smokeping/app/backend" | "${HOMELAB_REPO_ROOT}/docker-images/smokeping/app/frontend")
    image_dockerfile="${image_context##*/}/Dockerfile"
    image_context="${image_context%/*}"
    ;;
*) ;;
esac
set -- docker buildx bake \
    --file "${HOMELAB_REPO_ROOT}/docker-images/.components/docker-bake.hcl" \
    --file "${HOMELAB_REPO_ROOT}/utils/others/docker-bake.hcl" \
    --set "image.context=${image_context}" \
    --set "image.dockerfile=${image_dockerfile}" \
    --set "image.tags=${image_tag}" \
    --set 'image.output=type=docker' \
    --allow "fs.read=${HOMELAB_REPO_ROOT}" \
    image

if [ -n "${image_platform}" ]; then
    set -- "${@}" \
        --set "component_busybox.platform=${image_platform}" \
        --set "component_entrypoint_rust_builder.platform=${image_platform}" \
        --set "component_healthcheck.platform=${image_platform}" \
        --set "image.platform=${image_platform}"
fi

exec "${@}"
