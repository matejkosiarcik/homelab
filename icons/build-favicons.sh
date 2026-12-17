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

## Crossroad ##

output_dir="$(git rev-parse --show-toplevel)/docker-images/crossroad/app/favicon"
prepare_output_dir "${output_dir}"
convert_image_full "${tmpdir}/other/crossroads.svg" "${output_dir}/favicon.png"
convert_image_draft 'magick -background none INPUT_FILE -resize 16x16 -density 300 OUTPUT_FILE' "${tmpdir}/other/crossroads.svg" "${tmpdir}/crossroad-favicon-16.png"
optimize_image "${tmpdir}/crossroad-favicon-16.png"
convert_image_draft 'magick -background none INPUT_FILE -resize 32x32 -density 300 OUTPUT_FILE' "${tmpdir}/other/crossroads.svg" "${tmpdir}/crossroad-favicon-32.png"
optimize_image "${tmpdir}/crossroad-favicon-32.png"
convert_ico "${tmpdir}/crossroad-favicon-16.png ${tmpdir}/crossroad-favicon-32.png" "${output_dir}/favicon.ico"
rm --force "${tmpdir}/crossroad-favicon-16.png" "${tmpdir}/crossroad-favicon-32.png"

## File-server icons ##

build_favicons() {
    image_name="${1}"
    output_dir="$(git rev-parse --show-toplevel)/${2}"
    input_image="${3}"

    prepare_output_dir "${output_dir}"
    convert_image_full "${input_image}" "${output_dir}/favicon.png"
    convert_image_draft 'magick -background none INPUT_FILE -resize 16x16 -gravity center -extent 16x16 -density 1200 OUTPUT_FILE' "${input_image}" "${tmpdir}/${image_name}-favicon-16.png"
    optimize_image "${tmpdir}/${image_name}-favicon-16.png"
    convert_image_draft 'magick -background none INPUT_FILE -resize 32x32 -gravity center -extent 32x32 -density 1200 OUTPUT_FILE' "${input_image}" "${tmpdir}/${image_name}-favicon-32.png"
    optimize_image "${tmpdir}/${image_name}-favicon-32.png"
    convert_ico "${tmpdir}/${image_name}-favicon-16.png ${tmpdir}/${image_name}-favicon-32.png" "${output_dir}/favicon.ico"
    rm --force "${tmpdir}/${image_name}-favicon-16.png" "${tmpdir}/${image_name}-favicon-32.png"
}

build_favicons certbot 'docker-images/certbot/app/icons' "${input_dir}/prebuild/lets-encrypt.png"
build_favicons dockerstats 'docker-images/docker-stats-exporter/app/icons' "${input_dir}/prebuild/dockerstats.png"
build_favicons nodeexporter 'docker-images/nodeexporter/app/icons' "${input_dir}/gitman-repositories/dashboard-icons/svg/prometheus-node-exporter.svg"
build_favicons samba 'docker-images/samba/app/icons' "${input_dir}/gitman-repositories/dashboard-icons/svg/samba-server.svg"
build_favicons unbound 'docker-images/unbound/app/icons' "${input_dir}/gitman-repositories/dashboard-icons/svg/unbound.svg"

## Dozzle Agent ##

output_dir="$(git rev-parse --show-toplevel)/docker-images/dozzle/agent/icons"
prepare_output_dir "${output_dir}"
convert_image_full "${input_dir}/prebuild/dozzleagent.png" "${output_dir}/favicon.png"
convert_image_draft 'magick -background none INPUT_FILE -resize 16x16 -density 1200 OUTPUT_FILE' "${input_dir}/prebuild/dozzleagent.png" "${tmpdir}/dozzleagent-favicon-16.png"
optimize_image "${tmpdir}/dozzleagent-favicon-16.png"
convert_image_draft 'magick -background none INPUT_FILE -resize 32x32 -density 1200 OUTPUT_FILE' "${input_dir}/prebuild/dozzleagent.png" "${tmpdir}/dozzleagent-favicon-32.png"
optimize_image "${tmpdir}/dozzleagent-favicon-32.png"
convert_ico "${tmpdir}/dozzleagent-favicon-16.png ${tmpdir}/dozzleagent-favicon-32.png" "${output_dir}/favicon.ico"
rm --force "${tmpdir}/dozzleagent-favicon-16.png" "${tmpdir}/dozzleagent-favicon-32.png"

## PreBudget ##

output_dir="$(git rev-parse --show-toplevel)/docker-images/prebudget/icons"
prepare_output_dir "${output_dir}"
convert_image_full "${input_dir}/prebuild/prebudget.png" "${output_dir}/favicon.png"
convert_image_draft 'magick -background none INPUT_FILE -resize 16x16 -density 1200 OUTPUT_FILE' "${input_dir}/prebuild/prebudget.png" "${tmpdir}/prebudget-favicon-16.png"
optimize_image "${tmpdir}/prebudget-favicon-16.png"
convert_image_draft 'magick -background none INPUT_FILE -resize 32x32 -density 1200 OUTPUT_FILE' "${input_dir}/prebuild/prebudget.png" "${tmpdir}/prebudget-favicon-32.png"
optimize_image "${tmpdir}/prebudget-favicon-32.png"
convert_ico "${tmpdir}/prebudget-favicon-16.png ${tmpdir}/prebudget-favicon-32.png" "${output_dir}/favicon.ico"
rm --force "${tmpdir}/prebudget-favicon-16.png" "${tmpdir}/prebudget-favicon-32.png"

# Renovatebot

output_dir="$(git rev-parse --show-toplevel)/docker-images/renovatebot/app/icons"
prepare_output_dir "${output_dir}"
convert_image_full "${tmpdir}/other/renovatebot.png" "${output_dir}/favicon.png"
convert_image_draft 'magick -background none INPUT_FILE -resize 16x16 -density 1200 OUTPUT_FILE' "${tmpdir}/other/renovatebot.png" "${tmpdir}/renovatebot-16.png"
optimize_image "${tmpdir}/renovatebot-16.png"
convert_image_draft 'magick -background none INPUT_FILE -resize 32x32 -density 1200 OUTPUT_FILE' "${tmpdir}/other/renovatebot.png" "${tmpdir}/renovatebot-32.png"
optimize_image "${tmpdir}/renovatebot-32.png"
convert_ico "${tmpdir}/renovatebot-16.png ${tmpdir}/renovatebot-32.png" "${output_dir}/favicon.ico"
rm --force "${tmpdir}/renovatebot-16.png" "${tmpdir}/renovatebot-32.png"

## Smtp4dev ###

output_dir="$(git rev-parse --show-toplevel)/docker-images/smtp4dev/app/icons"
prepare_output_dir "${output_dir}"
convert_image_full "${tmpdir}/other/smtp4dev-favicon.png" "${output_dir}/favicon.png"
convert_image_draft 'magick -background none INPUT_FILE -resize 16x16 -density 1200 OUTPUT_FILE' "${tmpdir}/other/smtp4dev-favicon.png" "${tmpdir}/smtp4dev-favicon-16.png"
optimize_image "${tmpdir}/smtp4dev-favicon-16.png"
convert_image_draft 'magick -background none INPUT_FILE -resize 32x32 -density 1200 OUTPUT_FILE' "${tmpdir}/other/smtp4dev-favicon.png" "${tmpdir}/smtp4dev-favicon-32.png"
optimize_image "${tmpdir}/smtp4dev-favicon-32.png"
convert_ico "${tmpdir}/smtp4dev-favicon-16.png ${tmpdir}/smtp4dev-favicon-32.png" "${output_dir}/favicon.ico"
rm --force "${tmpdir}/smtp4dev-favicon-16.png" "${tmpdir}/smtp4dev-favicon-32.png"

## Test favicons ##

output_dir="$(git rev-parse --show-toplevel)/docker-images/favicons/app/test-icons"
prepare_output_dir "${output_dir}"
convert_image_full "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/ns.svg" "${output_dir}/test.png"
convert_image_draft 'magick -background none INPUT_FILE -resize 16x16 -density 1200 OUTPUT_FILE' "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/ns.svg" "${tmpdir}/test-16.png"
optimize_image "${tmpdir}/test-16.png"
convert_image_draft 'magick -background none INPUT_FILE -resize 32x32 -density 1200 OUTPUT_FILE' "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/ns.svg" "${tmpdir}/test-32.png"
optimize_image "${tmpdir}/test-32.png"
convert_ico "${tmpdir}/test-16.png ${tmpdir}/test-32.png" "${output_dir}/test.ico"
rm --force "${tmpdir}/test-16.png" "${tmpdir}/test-32.png"

### Cleanup ###

rm --recursive --force "${tmpdir}"
unset tmpdir
