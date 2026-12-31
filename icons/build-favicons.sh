#!/bin/sh
set -euf

cd "$(dirname "${0}")"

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

mode=''
only_pattern=''
if [ "${HOMELAB_ENV-}" != '' ]; then
    mode="${HOMELAB_ENV}"
fi
while [ "${#}" -gt 0 ]; do
    case "${1}" in
    -d | --dev)
        mode='dev'
        shift
        ;;
    -p | --prod)
        mode='prod'
        shift
        ;;
    --only)
        # shellcheck disable=SC2034
        only_pattern="${2}"
        shift 2
        ;;
    *)
        log ERROR "$(printf 'Unknown argument %s' "${1}")"
        exit 1
        ;;
    esac
done
HOMELAB_ENV="${mode}"

input_dir="$(git rev-parse --show-toplevel)/icons"
output_dir="$(git rev-parse --show-toplevel)/docker-images/favicons/app/icons"

tmpdir=''
# shellcheck source=/dev/null
. "$(dirname "${0}")/.build-utils.sh"

# shellcheck disable=SC2034
default_image_size='64x64'
# shellcheck disable=SC2034
default_convert_options='magick -density 300 -background none -bordercolor transparent INPUT_FILE -resize RESOLUTION -density 300 OUTPUT_FILE'

prepare_output_dir "${output_dir}"

## Dashboard Icons ##

convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/tailscale-light.svg" "${output_dir}/tailscale.png"

## Other ##

convert_image_full "${input_dir}/gitman-repositories/homer-icons/png/docker-moby.png" "${output_dir}/docker.png"

## Prebuilds ##

convert_image_full "${input_dir}/prebuild/dockercache.png" "${output_dir}/dockercache.png"
convert_image_full "${input_dir}/prebuild/gitcache.png" "${output_dir}/gitcache.png"
convert_image_full "${input_dir}/prebuild/npmcache.png" "${output_dir}/npmcache.png"
convert_image_full "${input_dir}/prebuild/ollama.png" "${output_dir}/ollama.png"

## File-server icons ##

build_favicons() {
    image_name="${1}"
    output_dir="$(git rev-parse --show-toplevel)/${2}"
    input_image="${3}"

    prepare_output_dir "${output_dir}"
    convert_image_full "${input_image}" "${output_dir}/favicon.png"
    convert_image_draft 'magick -background none INPUT_FILE -resize 16x16 -gravity center -extent 16x16 -density 300 OUTPUT_FILE' "${input_image}" "${tmpdir}/${image_name}-favicon-16.png"
    optimize_image "${tmpdir}/${image_name}-favicon-16.png"
    convert_image_draft 'magick -background none INPUT_FILE -resize 32x32 -gravity center -extent 32x32 -density 300 OUTPUT_FILE' "${input_image}" "${tmpdir}/${image_name}-favicon-32.png"
    optimize_image "${tmpdir}/${image_name}-favicon-32.png"
    convert_ico "${tmpdir}/${image_name}-favicon-16.png ${tmpdir}/${image_name}-favicon-32.png" "${output_dir}/favicon.ico"
    rm --force "${tmpdir}/${image_name}-favicon-16.png" "${tmpdir}/${image_name}-favicon-32.png"
}

build_favicons crossroad 'docker-images/crossroad/app/favicon' "${tmpdir}/other/crossroads.svg"
build_favicons certbot 'docker-images/file-server/app/files/certbot' "${input_dir}/prebuild/lets-encrypt.png"
build_favicons dockerstats 'docker-images/file-server/app/files/dockerstats' "${input_dir}/prebuild/dockerstats.png"
build_favicons nodeexporter 'docker-images/file-server/app/files/nodeexporter' "${input_dir}/gitman-repositories/dashboard-icons/svg/prometheus-node-exporter.svg"
build_favicons samba 'docker-images/file-server/app/files/samba' "${input_dir}/gitman-repositories/dashboard-icons/svg/samba-server.svg"
build_favicons unbound 'docker-images/file-server/app/files/unbound' "${input_dir}/gitman-repositories/dashboard-icons/svg/unbound.svg"
build_favicons unbound-blackhole 'docker-images/file-server/app/files/unbound-blackhole' "${input_dir}/gitman-repositories/dashboard-icons/svg/unbound.svg"
build_favicons dozzleagent 'docker-images/file-server/app/files/dozzleagent' "${input_dir}/prebuild/dozzleagent.png"
build_favicons prebudget 'docker-images/prebudget/icons' "${input_dir}/prebuild/prebudget.png"
build_favicons prunemate-agent 'docker-images/file-server/app/files/prunemate-agent' "${input_dir}/gitman-repositories/dashboard-icons/svg/prunemate.svg"
build_favicons renovatebot 'docker-images/file-server/app/files/renovatebot' "${tmpdir}/other/renovatebot.png"
build_favicons smtp4dev 'docker-images/smtp4dev/app/icons' "${tmpdir}/other/smtp4dev-favicon.png"

## Test favicons ##

output_dir="$(git rev-parse --show-toplevel)/docker-images/favicons/app/test-icons"
prepare_output_dir "${output_dir}"
convert_image_full "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/ns.svg" "${output_dir}/test.png"
convert_image_draft 'magick -background none INPUT_FILE -resize 16x16 -density 300 OUTPUT_FILE' "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/ns.svg" "${tmpdir}/test-16.png"
optimize_image "${tmpdir}/test-16.png"
convert_image_draft 'magick -background none INPUT_FILE -resize 32x32 -density 300 OUTPUT_FILE' "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/ns.svg" "${tmpdir}/test-32.png"
optimize_image "${tmpdir}/test-32.png"
convert_ico "${tmpdir}/test-16.png ${tmpdir}/test-32.png" "${output_dir}/test.ico"
rm --force "${tmpdir}/test-16.png" "${tmpdir}/test-32.png"

### Cleanup ###

rm --recursive --force "${tmpdir}"
unset tmpdir
