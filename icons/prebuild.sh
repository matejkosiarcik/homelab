#!/bin/sh
set -euf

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
# shellcheck disable=SC2248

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
output_dir="$(git rev-parse --show-toplevel)/icons/prebuild"

tmpdir=''
# shellcheck source=/dev/null
. "$(dirname "${0}")/.build-utils.sh"

# shellcheck disable=SC2034
default_image_size='512x512'
# shellcheck disable=SC2034
default_convert_options='magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize RESOLUTION -density 2000 OUTPUT_FILE'

prepare_output_dir "${output_dir}"

### Simple icons ###

# Cache
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 1000x1000 -border 50 OUTPUT_FILE' "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/pvc.svg" "${tmpdir}/cache.png"
convert_image_full "${tmpdir}/cache.png" "${output_dir}/cache.png"

# Cloud
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 1000x1000 -border 20 OUTPUT_FILE' "${tmpdir}/13_05_osa_icons_svg/osa_cloud.svg" "${tmpdir}/cloud.png"
convert_image_full "${tmpdir}/cloud.png" "${output_dir}/cloud.png"

# Prometheus
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 1000x1000 -border 50 OUTPUT_FILE' "${input_dir}/gitman-repositories/homer-icons/svg/prometheus.svg" "${tmpdir}/prometheus-background.png"
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 1000x1000 -border 20 OUTPUT_FILE' "${input_dir}/gitman-repositories/homer-icons/svg/prometheus.svg" "${tmpdir}/prometheus-alone.png"
convert_image_full "${tmpdir}/prometheus-alone.png" "${output_dir}/prometheus.png"

# Rounded Squid
convert_image_draft 'magick INPUT_FILE \( +clone -alpha extract -draw "fill black roundrectangle 0,0 %[w],%[h] 12,12" -negate \) -alpha off -compose CopyOpacity -composite OUTPUT_FILE' "${tmpdir}/other/squid.jpg" "${tmpdir}/squid.png"
convert_image_full "${tmpdir}/squid.png" "${output_dir}/squid.png"

### Combined icons ###

# PreBudget
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 1000x1000 -density 2000 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/actual-budget.png" "${tmpdir}/actualbudget.png"
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 375x375 -density 2000 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/csv.png" "${tmpdir}/csv.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity SouthEast -geometry -25+0 -composite OUTPUT_FILE' "${tmpdir}/actualbudget.png" "${tmpdir}/csv.png" "${tmpdir}/prebudget.png"
convert_image_full "${tmpdir}/prebudget.png" "${output_dir}/prebudget.png"
rm --force "${tmpdir}/actualbudget.png" "${tmpdir}/csv.png" "${tmpdir}/prebudget.png"

# Servers
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 1000x1000 -border 10 -density 2000 OUTPUT_FILE' "${tmpdir}/13_05_osa_icons_svg/osa_server.svg" "${tmpdir}/servers-1.png"
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 650x650 -density 2000 OUTPUT_FILE' "${tmpdir}/13_05_osa_icons_svg/osa_server.svg" "${tmpdir}/servers-2.png"
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 550x550 -density 2000 OUTPUT_FILE' "${tmpdir}/13_05_osa_icons_svg/osa_server.svg" "${tmpdir}/servers-3.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry -200+175 -composite -resize 1000x1000 OUTPUT_FILE' "${tmpdir}/servers-1.png" "${tmpdir}/servers-2.png" "${tmpdir}/servers-4.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +200+225 -composite -resize 1000x1000 OUTPUT_FILE' "${tmpdir}/servers-4.png" "${tmpdir}/servers-3.png" "${tmpdir}/servers-5.png"
convert_image_full "${tmpdir}/servers-5.png" "${output_dir}/servers.png"
rm --force "${tmpdir}/servers-1.png" "${tmpdir}/servers-2.png" "${tmpdir}/servers-3.png" "${tmpdir}/servers-4.png" "${tmpdir}/servers-5.png"

# Personal devices
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 1000x1000 -border 10 -density 2000 OUTPUT_FILE' "${tmpdir}/13_05_osa_icons_svg/osa_laptop.svg" "${tmpdir}/laptop.png"
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize "800x800" -density 2000 OUTPUT_FILE' "${tmpdir}/13_05_osa_icons_svg/osa_iPhone.svg" "${tmpdir}/phone.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +275+100 -composite -resize 1000x1000 OUTPUT_FILE' "${tmpdir}/laptop.png" "${tmpdir}/phone.png" "${tmpdir}/personal-devices.png"
convert_image_full "${tmpdir}/personal-devices.png" "${output_dir}/personal-devices.png"
rm --force "${tmpdir}/personal-devices.png"

### Icons with background ###

magick -size 1000x1000 xc:#ffffffef "${tmpdir}/white-background.png"
magick -size 1000x1000 xc:black -fill white -draw "roundRectangle 0,0,1000,1000 80,80" "${tmpdir}/white-background-mask.png"
magick "${tmpdir}/white-background.png" "${tmpdir}/white-background-mask.png" -alpha Off -compose CopyOpacity -composite "${tmpdir}/white-background.png"
magick "${tmpdir}/white-background.png" -define png:color-type=6 "${tmpdir}/white-background.png"

# DWService with custom background
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 900x900 -density 2000 OUTPUT_FILE' "${tmpdir}/other/dwservice.png" "${tmpdir}/dwservice-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -composite OUTPUT_FILE' "${tmpdir}/white-background.png" "${tmpdir}/dwservice-foreground.png" "${tmpdir}/dwservice.png"
convert_image_full "${tmpdir}/dwservice.png" "${output_dir}/dwservice.png"
rm --force "${tmpdir}/dwservice-foreground.png" "${tmpdir}/dwservice.png"

# Let's Encrypt
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 900x900 -density 2000 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/lets-encrypt.svg" "${tmpdir}/lets-encrypt-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +0+0 -composite OUTPUT_FILE' "${tmpdir}/white-background.png" "${tmpdir}/lets-encrypt-foreground.png" "${tmpdir}/lets-encrypt.png"
convert_image_full "${tmpdir}/lets-encrypt.png" "${output_dir}/lets-encrypt.png"
rm --force "${tmpdir}/lets-encrypt-foreground.png" "${tmpdir}/lets-encrypt.png"

# LibreTranslate
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 850x850 -density 2000 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/libretranslate.svg" "${tmpdir}/libretranslate-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +0+0 -composite OUTPUT_FILE' "${tmpdir}/white-background.png" "${tmpdir}/libretranslate-foreground.png" "${tmpdir}/libretranslate.png"
convert_image_full "${tmpdir}/libretranslate.png" "${output_dir}/libretranslate.png"
rm --force "${tmpdir}/libretranslate-foreground.png" "${tmpdir}/libretranslate.png"

# Ollama
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 1000x1000 -density 2000 OUTPUT_FILE' "${tmpdir}/other/openwebui.png" "${tmpdir}/openwebui-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +0+0 -composite OUTPUT_FILE' "${tmpdir}/white-background.png" "${tmpdir}/openwebui-foreground.png" "${tmpdir}/openwebui.png"
convert_image_full "${tmpdir}/openwebui.png" "${output_dir}/openwebui.png"
rm --force "${tmpdir}/openwebui-foreground.png" "${tmpdir}/openwebui.png"

# Open WebUI
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 850x850 -density 2000 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/ollama.svg" "${tmpdir}/ollama-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +0+0 -composite OUTPUT_FILE' "${tmpdir}/white-background.png" "${tmpdir}/ollama-foreground.png" "${tmpdir}/ollama.png"
convert_image_full "${tmpdir}/ollama.png" "${output_dir}/ollama.png"
rm --force "${tmpdir}/ollama-foreground.png" "${tmpdir}/ollama.png"

# Smtp4dev with custom background
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 875x875 -density 2000 OUTPUT_FILE' "${tmpdir}/other/smtp4dev-custom.png" "${tmpdir}/smtp4dev-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +0+0 -composite OUTPUT_FILE' "${tmpdir}/white-background.png" "${tmpdir}/smtp4dev-foreground.png" "${tmpdir}/smtp4dev.png"
convert_image_full "${tmpdir}/smtp4dev.png" "${output_dir}/smtp4dev.png"
rm --force "${tmpdir}/smtp4dev-foreground.png" "${tmpdir}/smtp4dev.png"

### Cronjobs ###

# Certificator
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 1000x1000 -density 2000 OUTPUT_FILE' "${input_dir}/prebuild/lets-encrypt.png" "${tmpdir}/lets-encrypt.png"
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 350x350 -density 2000 OUTPUT_FILE' "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/cronjob.svg" "${tmpdir}/cronjob.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity NorthEast -geometry +0+0 -composite -resize 1000x1000 OUTPUT_FILE' "${tmpdir}/lets-encrypt.png" "${tmpdir}/cronjob.png" "${tmpdir}/certificator.png"
convert_image_full "${tmpdir}/certificator.png" "${output_dir}/certificator.png"

### Layered diagram icons ###

# Backup script
if should_generate_icon "${input_dir}/gitman-repositories/homer-icons/png/chromium.png" "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/cronjob.svg" "${tmpdir}/other/playwright.svg" "${output_dir}/backup-script.png"; then
    magick -size 1000x1000 xc:none \
        \( "${input_dir}/gitman-repositories/homer-icons/png/chromium.png" -background none -resize 1000x1000 \) -gravity Center -geometry +0+0 -composite \
        \( "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/cronjob.svg" -background none -resize 400x400 \) -gravity NorthEast -geometry +0+0 -composite \
        \( "${tmpdir}/other/playwright.svg" -background none -resize 600x600 \) -gravity SouthEast -geometry +63+125 -composite \
        "${tmpdir}/backup-script.png"
    convert_image_full "${tmpdir}/backup-script.png" "${output_dir}/backup-script.png"
    rm --force "${tmpdir}/backup-script.png"
fi

# Docker registry
if should_generate_icon "${input_dir}/prebuild/cloud.png" "${input_dir}/gitman-repositories/homer-icons/png/docker-moby.png" "${output_dir}/docker-registry.png"; then
    magick -size 1000x1000 xc:none \
        \( "${input_dir}/prebuild/cloud.png" -background none -resize 1000x1000 \) -gravity Center -geometry +0+0 -composite \
        \( "${input_dir}/gitman-repositories/homer-icons/png/docker-moby.png" -background none -resize 625x625 \) -gravity SouthEast -geometry +0+0 -composite \
        "${tmpdir}/docker-registry.png"
    convert_image_full "${tmpdir}/docker-registry.png" "${output_dir}/docker-registry.png"
    rm --force "${tmpdir}/docker-registry.png"
fi

# Docker stats
if should_generate_icon "${input_dir}/gitman-repositories/homer-icons/png/docker-moby.png" "${input_dir}/other/line-graph.png" "${output_dir}/dockerstats.png"; then
    magick -size 1000x1000 xc:none \
        \( "${input_dir}/gitman-repositories/homer-icons/png/docker-moby.png" -background none -resize 1000x1000 \) -gravity Center -composite \
        \( -size 375x375 xc:none -fill '#f8fafc' -stroke '#1d4ed8' -strokewidth 18 -draw 'circle 187,187 187,8' \
        \( "${input_dir}/other/line-graph.png" -background none -resize 330x330 \) -gravity Center -composite \
        \) -gravity SouthEast -geometry +0+0 -composite \
        "${tmpdir}/dockerstats.png"
    convert_image_full "${tmpdir}/dockerstats.png" "${output_dir}/dockerstats.png"
    rm --force "${tmpdir}/dockerstats.png"
fi

# Dozzle agent (single
if should_generate_icon "${input_dir}/gitman-repositories/homer-icons/png/dozzle.png" "${output_dir}/dozzleagent.png"; then
    magick -size 1000x1000 xc:none \
        \( "${input_dir}/gitman-repositories/homer-icons/png/dozzle.png" -background none -resize 1000x1000 \) -gravity Center -composite \
        \( -size 300x300 xc:none -fill '#2563eb' -stroke '#ffffff' -strokewidth 25 -draw 'circle 150,150 150,20' -fill none -stroke '#ffffff' -strokewidth 45 -draw 'line 65,240 150,60 line 150,60 235,240 line 95,185 205,185' \) -gravity NorthEast -geometry +0+0 -composite \
        "${tmpdir}/dozzleagent.png"
    convert_image_full "${tmpdir}/dozzleagent.png" "${output_dir}/dozzleagent.png"
    rm --force "${tmpdir}/dozzleagent.png"
fi

# Dozzle agents (multiple)
if should_generate_icon "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/job.svg" "${input_dir}/gitman-repositories/homer-icons/png/dozzle.png" "${output_dir}/dozzleagents.png"; then
    magick -size 1000x1000 xc:none \
        \( "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/job.svg" -background none -resize 1000x1000 \) -gravity Center -geometry +0+0 -composite \
        \( "${input_dir}/gitman-repositories/homer-icons/png/dozzle.png" -background none -resize 500x500 \) -gravity SouthEast -geometry +0+63 -composite \
        "${tmpdir}/dozzleagents.png"
    convert_image_full "${tmpdir}/dozzleagents.png" "${output_dir}/dozzleagents.png"
    rm --force "${tmpdir}/dozzleagents.png"
fi

# Public DNS
if should_generate_icon "${input_dir}/prebuild/cloud.png" "${input_dir}/gitman-repositories/homer-icons/png/azuredns.png" "${output_dir}/public-dns.png"; then
    magick -size 1000x1000 xc:none \
        \( "${input_dir}/prebuild/cloud.png" -background none -resize 1000x1000 \) -gravity Center -geometry +0+0 -composite \
        \( "${input_dir}/gitman-repositories/homer-icons/png/azuredns.png" -background none -resize 500x500 \) -gravity Center -geometry +250+125 -composite \
        "${tmpdir}/public-dns.png"
    convert_image_full "${tmpdir}/public-dns.png" "${output_dir}/public-dns.png"
    rm --force "${tmpdir}/public-dns.png"
fi

# ReportPortal migrations
if should_generate_icon "${tmpdir}/other/reportportal.svg" "${input_dir}/gitman-repositories/bash-logo/assets/Logos/Icons/SVG/512x512_white.svg" "${output_dir}/reportportal-migrations.png"; then
    magick -size 1000x1000 xc:none \
        \( -density 2000 -background none -bordercolor transparent "${tmpdir}/other/reportportal.svg" -resize 1000x1000 -resize 812x812 \) -gravity NorthWest -geometry +0+200 -composite \
        \( "${input_dir}/gitman-repositories/bash-logo/assets/Logos/Icons/SVG/512x512_white.svg" -background none -resize 400x400 \) -gravity NorthEast -geometry +0+0 -composite \
        "${tmpdir}/reportportal-migrations.png"
    convert_image_full "${tmpdir}/reportportal-migrations.png" "${output_dir}/reportportal-migrations.png"
    rm --force "${tmpdir}/reportportal-migrations.png"
fi

# RenovateBot cronjob
if should_generate_icon "${tmpdir}/other/renovatebot.png" "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/cronjob.svg" "${output_dir}/renovatebot-cronjob.png"; then
    magick -size 1000x1000 xc:none \
        \( "${tmpdir}/other/renovatebot.png" -background none -resize 1000x1000 \) -gravity Center -geometry +0+0 -composite \
        \( "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/cronjob.svg" -background none -resize 400x400 \) -gravity NorthEast -geometry +0+0 -composite \
        "${tmpdir}/renovatebot-cronjob.png"
    convert_image_full "${tmpdir}/renovatebot-cronjob.png" "${output_dir}/renovatebot-cronjob.png"
    rm --force "${tmpdir}/renovatebot-cronjob.png"
fi

# Smart home devices
if should_generate_icon "${tmpdir}/13_05_osa_icons_svg/osa_home.svg" "${tmpdir}/other/iot.png" "${output_dir}/smart-home-devices.png"; then
    magick -size 1000x1000 xc:none \
        \( "${tmpdir}/13_05_osa_icons_svg/osa_home.svg" -background none -resize 1000x1000 \) -gravity Center -geometry +0+0 -composite \
        \( "${tmpdir}/other/iot.png" -background none -resize 600x600 \) -gravity NorthEast -geometry +20+20 -composite \
        "${tmpdir}/smart-home-devices.png"
    convert_image_full "${tmpdir}/smart-home-devices.png" "${output_dir}/smart-home-devices.png"
    rm --force "${tmpdir}/smart-home-devices.png"
fi

# Unbound blackhole
if should_generate_icon "${input_dir}/gitman-repositories/dashboard-icons/png/unbound.png" "${input_dir}/other/stop-sign-hand.png" "${output_dir}/unbound-blackhole.png"; then
    magick -size 1000x1000 xc:none \
        \( "${input_dir}/gitman-repositories/dashboard-icons/png/unbound.png" -background none -resize 1000x1000 \) -gravity Center -geometry +0+0 -composite \
        \( "${input_dir}/other/stop-sign-hand.png" -background none -resize 400x400 \) -gravity SouthEast -geometry +0+0 -composite \
        "${tmpdir}/unbound-blackhole.png"
    convert_image_full "${tmpdir}/unbound-blackhole.png" "${output_dir}/unbound-blackhole.png"
    rm --force "${tmpdir}/unbound-blackhole.png"
fi

### Cache ###

# APT cache proxy
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 450x450 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/debian-linux.svg" "${tmpdir}/debian.png"
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 450x450 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/ubuntu-linux.svg" "${tmpdir}/ubuntu.png"
convert_image_draft_3 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +225+300 -composite INPUT_FILE3 -gravity Center -geometry "-225+300" -composite OUTPUT_FILE' "${tmpdir}/cache.png" "${tmpdir}/ubuntu.png" "${tmpdir}/debian.png" "${tmpdir}/apt-cache.png"
convert_image_full "${tmpdir}/apt-cache.png" "${output_dir}/apt-cache.png"
rm --force "${tmpdir}/debian.png" "${tmpdir}/ubuntu.png" "${tmpdir}/apt-cache.png"

# Docker cache proxy
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 700x700 OUTPUT_FILE' "${input_dir}/gitman-repositories/homer-icons/png/docker-moby.png" "${tmpdir}/docker.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +175+275 -composite OUTPUT_FILE' "${tmpdir}/cache.png" "${tmpdir}/docker.png" "${tmpdir}/dockercache.png"
convert_image_full "${tmpdir}/dockercache.png" "${output_dir}/dockercache.png"
rm --force "${tmpdir}/docker.png" "${tmpdir}/dockercache.png"

# Git cache proxy
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/git.svg" "${tmpdir}/git.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +275+275 -composite OUTPUT_FILE' "${tmpdir}/cache.png" "${tmpdir}/git.png" "${tmpdir}/gitcache.png"
convert_image_full "${tmpdir}/gitcache.png" "${output_dir}/gitcache.png"
rm --force "${tmpdir}/git.png" "${tmpdir}/gitcache.png"

# NPM cache proxy
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 750x750 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/npm.svg" "${tmpdir}/npm.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +150+400 -composite OUTPUT_FILE' "${tmpdir}/cache.png" "${tmpdir}/npm.png" "${tmpdir}/npmcache.png"
convert_image_full "${tmpdir}/npmcache.png" "${output_dir}/npmcache.png"
rm --force "${tmpdir}/npm.png" "${tmpdir}/npmcache.png"

# PyPi cache proxy
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 600x600 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/python.svg" "${tmpdir}/python.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +225+225 -composite OUTPUT_FILE' "${tmpdir}/cache.png" "${tmpdir}/python.png" "${tmpdir}/pypi-cache.png"
convert_image_full "${tmpdir}/pypi-cache.png" "${output_dir}/pypi-cache.png"
rm --force "${tmpdir}/python.png" "${tmpdir}/pypi-cache.png"

# RubyGems cache proxy
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/ruby.svg" "${tmpdir}/ruby.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +275+300 -composite OUTPUT_FILE' "${tmpdir}/cache.png" "${tmpdir}/ruby.png" "${tmpdir}/rubygems-cache.png"
convert_image_full "${tmpdir}/rubygems-cache.png" "${output_dir}/rubygems-cache.png"
rm --force "${tmpdir}/ruby.png" "${tmpdir}/rubygems-cache.png"

### Cloud ###

# APT remote registry
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 400x400 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/debian-linux.svg" "${tmpdir}/debian.png"
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 400x400 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/ubuntu-linux.svg" "${tmpdir}/ubuntu.png"
convert_image_draft_3 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +250+175 -composite INPUT_FILE3 -gravity Center -geometry "-150+175" -composite OUTPUT_FILE' "${tmpdir}/cloud.png" "${tmpdir}/ubuntu.png" "${tmpdir}/debian.png" "${tmpdir}/apt-cloud.png"
convert_image_full "${tmpdir}/apt-cloud.png" "${output_dir}/apt-cloud.png"
rm --force "${tmpdir}/debian.png" "${tmpdir}/ubuntu.png" "${tmpdir}/apt-cloud.png"

# Docker remote registry
convert_image_draft 'magick -background none -bordercolor transparent INPUT_FILE -resize 600x600 OUTPUT_FILE' "${input_dir}/gitman-repositories/homer-icons/png/docker-moby.png" "${tmpdir}/docker.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +200+200 -composite OUTPUT_FILE' "${tmpdir}/cloud.png" "${tmpdir}/docker.png" "${tmpdir}/docker-cloud.png"
convert_image_full "${tmpdir}/docker-cloud.png" "${output_dir}/docker-cloud.png"

# Git remote registry
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/git.svg" "${tmpdir}/git.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +200+200 -composite OUTPUT_FILE' "${tmpdir}/cloud.png" "${tmpdir}/git.png" "${tmpdir}/git-cloud.png"
convert_image_full "${tmpdir}/git-cloud.png" "${output_dir}/git-cloud.png"

# NPM remote registry
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 750x750 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/npm.svg" "${tmpdir}/npm.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +100+200 -composite OUTPUT_FILE' "${tmpdir}/cloud.png" "${tmpdir}/npm.png" "${tmpdir}/npm-cloud.png"
convert_image_full "${tmpdir}/npm-cloud.png" "${output_dir}/npm-cloud.png"

# PyPi remote registry
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 550x550 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/python.svg" "${tmpdir}/python.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +200+200 -composite OUTPUT_FILE' "${tmpdir}/cloud.png" "${tmpdir}/python.png" "${tmpdir}/pypi-cloud.png"
convert_image_full "${tmpdir}/pypi-cloud.png" "${output_dir}/pypi-cloud.png"

# RubyGems remote registry
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 400x400 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/ruby.svg" "${tmpdir}/ruby.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +275+150 -composite OUTPUT_FILE' "${tmpdir}/cloud.png" "${tmpdir}/ruby.png" "${tmpdir}/rubygems-cloud.png"
convert_image_full "${tmpdir}/rubygems-cloud.png" "${output_dir}/rubygems-cloud.png"

## Prometheus exporters

# Apache Prometheus exporter
cp "${tmpdir}/other/apache.svg" "${tmpdir}/apache.svg"
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 800x800 OUTPUT_FILE' "${tmpdir}/apache.svg" "${tmpdir}/apache.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry "+325+150" -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/apache.png" "${tmpdir}/apache-prometheus-exporter.png"
convert_image_full "${tmpdir}/apache-prometheus-exporter.png" "${output_dir}/apache-prometheus-exporter.png"

# Btrfs Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${tmpdir}/other/btrfs.svg" "${tmpdir}/btrfs-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/btrfs-prometheus-exporter-foreground.png" "${tmpdir}/btrfs-prometheus-exporter.png"
convert_image_full "${tmpdir}/btrfs-prometheus-exporter.png" "${output_dir}/btrfs-prometheus-exporter.png"

# Cassandra Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/apache-cassandra.png" "${tmpdir}/cassandra-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/cassandra-prometheus-exporter-foreground.png" "${tmpdir}/cassandra-prometheus-exporter.png"
convert_image_full "${tmpdir}/cassandra-prometheus-exporter.png" "${output_dir}/cassandra-prometheus-exporter.png"

# Ceph Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 -background none -bordercolor none -border 12 \( +clone -channel A -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond +channel -fill white -colorize 100 \) +swap -compose over -composite OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/ceph.png" "${tmpdir}/ceph-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/ceph-prometheus-exporter-foreground.png" "${tmpdir}/ceph-prometheus-exporter.png"
convert_image_full "${tmpdir}/ceph-prometheus-exporter.png" "${output_dir}/ceph-prometheus-exporter.png"

# ClickHouse Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/clickhouse.png" "${tmpdir}/clickhouse-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/clickhouse-prometheus-exporter-foreground.png" "${tmpdir}/clickhouse-prometheus-exporter.png"
convert_image_full "${tmpdir}/clickhouse-prometheus-exporter.png" "${output_dir}/clickhouse-prometheus-exporter.png"

# CouchDB Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 -background none -bordercolor none -border 12 \( +clone -channel A -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond +channel -fill white -colorize 100 \) +swap -compose over -composite OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/couchdb.png" "${tmpdir}/couchdb-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/couchdb-prometheus-exporter-foreground.png" "${tmpdir}/couchdb-prometheus-exporter.png"
convert_image_full "${tmpdir}/couchdb-prometheus-exporter.png" "${output_dir}/couchdb-prometheus-exporter.png"

# DuckDB Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/devicon/icons/duckdb/duckdb-original.svg" "${tmpdir}/duckdb-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/duckdb-prometheus-exporter-foreground.png" "${tmpdir}/duckdb-prometheus-exporter.png"
convert_image_full "${tmpdir}/duckdb-prometheus-exporter.png" "${output_dir}/duckdb-prometheus-exporter.png"

# DynamoDB Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/aws-dynamodb.png" "${tmpdir}/dynamodb-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/dynamodb-prometheus-exporter-foreground.png" "${tmpdir}/dynamodb-prometheus-exporter.png"
convert_image_full "${tmpdir}/dynamodb-prometheus-exporter.png" "${output_dir}/dynamodb-prometheus-exporter.png"

# Elasticsearch Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/elasticsearch.png" "${tmpdir}/elasticsearch-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/elasticsearch-prometheus-exporter-foreground.png" "${tmpdir}/elasticsearch-prometheus-exporter.png"
convert_image_full "${tmpdir}/elasticsearch-prometheus-exporter.png" "${output_dir}/elasticsearch-prometheus-exporter.png"

# Etcd Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/etcd.png" "${tmpdir}/etcd-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/etcd-prometheus-exporter-foreground.png" "${tmpdir}/etcd-prometheus-exporter.png"
convert_image_full "${tmpdir}/etcd-prometheus-exporter.png" "${output_dir}/etcd-prometheus-exporter.png"

# Filesystem Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/files.png" "${tmpdir}/filesystem-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/filesystem-prometheus-exporter-foreground.png" "${tmpdir}/filesystem-prometheus-exporter.png"
convert_image_full "${tmpdir}/filesystem-prometheus-exporter.png" "${output_dir}/filesystem-prometheus-exporter.png"

# Garage Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 -background none -bordercolor none -border 12 \( +clone -channel A -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond +channel -fill white -colorize 100 \) +swap -compose over -composite OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/garage.png" "${tmpdir}/garage-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/garage-prometheus-exporter-foreground.png" "${tmpdir}/garage-prometheus-exporter.png"
convert_image_full "${tmpdir}/garage-prometheus-exporter.png" "${output_dir}/garage-prometheus-exporter.png"

# InfluxDB Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/influxdb.png" "${tmpdir}/influxdb-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/influxdb-prometheus-exporter-foreground.png" "${tmpdir}/influxdb-prometheus-exporter.png"
convert_image_full "${tmpdir}/influxdb-prometheus-exporter.png" "${output_dir}/influxdb-prometheus-exporter.png"

# MariaDB Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/mariadb.png" "${tmpdir}/mariadb-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/mariadb-prometheus-exporter-foreground.png" "${tmpdir}/mariadb-prometheus-exporter.png"
convert_image_full "${tmpdir}/mariadb-prometheus-exporter.png" "${output_dir}/mariadb-prometheus-exporter.png"

# Memcached Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/devicon/icons/memcached/memcached-original.svg" "${tmpdir}/memcached-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/memcached-prometheus-exporter-foreground.png" "${tmpdir}/memcached-prometheus-exporter.png"
convert_image_full "${tmpdir}/memcached-prometheus-exporter.png" "${output_dir}/memcached-prometheus-exporter.png"

# MinIO Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 -background none -bordercolor none -border 12 \( +clone -channel A -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond +channel -fill white -colorize 100 \) +swap -compose over -composite OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/minio.png" "${tmpdir}/minio-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/minio-prometheus-exporter-foreground.png" "${tmpdir}/minio-prometheus-exporter.png"
convert_image_full "${tmpdir}/minio-prometheus-exporter.png" "${output_dir}/minio-prometheus-exporter.png"

# MongoDB Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/mongodb.png" "${tmpdir}/mongodb-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/mongodb-prometheus-exporter-foreground.png" "${tmpdir}/mongodb-prometheus-exporter.png"
convert_image_full "${tmpdir}/mongodb-prometheus-exporter.png" "${output_dir}/mongodb-prometheus-exporter.png"

# MSSQL Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 -background none -bordercolor none -border 12 \( +clone -channel A -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond +channel -fill white -colorize 100 \) +swap -compose over -composite OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/microsoft-sql-server.png" "${tmpdir}/mssql-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/mssql-prometheus-exporter-foreground.png" "${tmpdir}/mssql-prometheus-exporter.png"
convert_image_full "${tmpdir}/mssql-prometheus-exporter.png" "${output_dir}/mssql-prometheus-exporter.png"

# MySQL Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 -background none -bordercolor none -border 12 \( +clone -channel A -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond +channel -fill white -colorize 100 \) +swap -compose over -composite OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/mysql.png" "${tmpdir}/mysql-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/mysql-prometheus-exporter-foreground.png" "${tmpdir}/mysql-prometheus-exporter.png"
convert_image_full "${tmpdir}/mysql-prometheus-exporter.png" "${output_dir}/mysql-prometheus-exporter.png"

# Neo4j Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/neo4j.png" "${tmpdir}/neo4j-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/neo4j-prometheus-exporter-foreground.png" "${tmpdir}/neo4j-prometheus-exporter.png"
convert_image_full "${tmpdir}/neo4j-prometheus-exporter.png" "${output_dir}/neo4j-prometheus-exporter.png"

# OpenSearch Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 -background none -bordercolor none -border 12 \( +clone -channel A -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond +channel -fill white -colorize 100 \) +swap -compose over -composite OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/opensearch.png" "${tmpdir}/opensearch-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/opensearch-prometheus-exporter-foreground.png" "${tmpdir}/opensearch-prometheus-exporter.png"
convert_image_full "${tmpdir}/opensearch-prometheus-exporter.png" "${output_dir}/opensearch-prometheus-exporter.png"

# Oracle Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 -background none -bordercolor none -border 12 \( +clone -channel A -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond +channel -fill white -colorize 100 \) +swap -compose over -composite OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/oracle.png" "${tmpdir}/oracle-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/oracle-prometheus-exporter-foreground.png" "${tmpdir}/oracle-prometheus-exporter.png"
convert_image_full "${tmpdir}/oracle-prometheus-exporter.png" "${output_dir}/oracle-prometheus-exporter.png"

# PiHole Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 600x600 OUTPUT_FILE' "${input_dir}/gitman-repositories/organizr/plugins/images/tabs/pihole.png" "${tmpdir}/pihole.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +325+225 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/pihole.png" "${tmpdir}/pihole-prometheus-exporter.png"
convert_image_full "${tmpdir}/pihole-prometheus-exporter.png" "${output_dir}/pihole-prometheus-exporter.png"

# PostGIS Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${tmpdir}/other/postgis.svg" "${tmpdir}/postgis-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/postgis-prometheus-exporter-foreground.png" "${tmpdir}/postgis-prometheus-exporter.png"
convert_image_full "${tmpdir}/postgis-prometheus-exporter.png" "${output_dir}/postgis-prometheus-exporter.png"

# Postgres Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/postgres.svg" "${tmpdir}/postgres-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/postgres-prometheus-exporter-foreground.png" "${tmpdir}/postgres-prometheus-exporter.png"
convert_image_full "${tmpdir}/postgres-prometheus-exporter.png" "${output_dir}/postgres-prometheus-exporter.png"

# Redis Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/svg/redis.svg" "${tmpdir}/redis-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/redis-prometheus-exporter-foreground.png" "${tmpdir}/redis-prometheus-exporter.png"
convert_image_full "${tmpdir}/redis-prometheus-exporter.png" "${output_dir}/redis-prometheus-exporter.png"

# S3 Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/s3.png" "${tmpdir}/s3-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/s3-prometheus-exporter-foreground.png" "${tmpdir}/s3-prometheus-exporter.png"
convert_image_full "${tmpdir}/s3-prometheus-exporter.png" "${output_dir}/s3-prometheus-exporter.png"

# SeaweedFS Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${tmpdir}/other/seaweedfs.svg" "${tmpdir}/seaweedfs-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/seaweedfs-prometheus-exporter-foreground.png" "${tmpdir}/seaweedfs-prometheus-exporter.png"
convert_image_full "${tmpdir}/seaweedfs-prometheus-exporter.png" "${output_dir}/seaweedfs-prometheus-exporter.png"

# SQL Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/vol.svg" "${tmpdir}/sql-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/sql-prometheus-exporter-foreground.png" "${tmpdir}/sql-prometheus-exporter.png"
convert_image_full "${tmpdir}/sql-prometheus-exporter.png" "${output_dir}/sql-prometheus-exporter.png"

# SQLite Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 -background none -bordercolor none -border 12 \( +clone -channel A -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond -morphology Dilate Diamond +channel -fill white -colorize 100 \) +swap -compose over -composite OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/sqlite.png" "${tmpdir}/sqlite-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/sqlite-prometheus-exporter-foreground.png" "${tmpdir}/sqlite-prometheus-exporter.png"
convert_image_full "${tmpdir}/sqlite-prometheus-exporter.png" "${output_dir}/sqlite-prometheus-exporter.png"

# Squid Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -resize 425x425 OUTPUT_FILE' "${output_dir}/squid.png" "${tmpdir}/squid.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +300+300 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/squid.png" "${tmpdir}/squid-prometheus-exporter.png"
convert_image_full "${tmpdir}/squid-prometheus-exporter.png" "${output_dir}/squid-prometheus-exporter.png"

# Supabase Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/supabase.png" "${tmpdir}/supabase-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/supabase-prometheus-exporter-foreground.png" "${tmpdir}/supabase-prometheus-exporter.png"
convert_image_full "${tmpdir}/supabase-prometheus-exporter.png" "${output_dir}/supabase-prometheus-exporter.png"

# Valkey Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/dashboard-icons/png/valkey.png" "${tmpdir}/valkey-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/valkey-prometheus-exporter-foreground.png" "${tmpdir}/valkey-prometheus-exporter.png"
convert_image_full "${tmpdir}/valkey-prometheus-exporter.png" "${output_dir}/valkey-prometheus-exporter.png"

# ZFS Prometheus exporter
convert_image_draft 'magick -density 2000 -background none -bordercolor transparent INPUT_FILE -trim +repage -resize 500x500 OUTPUT_FILE' "${input_dir}/gitman-repositories/homer-icons/png/openzfs.png" "${tmpdir}/zfs-prometheus-exporter-foreground.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity Center -geometry +260+220 -composite OUTPUT_FILE' "${tmpdir}/prometheus-background.png" "${tmpdir}/zfs-prometheus-exporter-foreground.png" "${tmpdir}/zfs-prometheus-exporter.png"
convert_image_full "${tmpdir}/zfs-prometheus-exporter.png" "${output_dir}/zfs-prometheus-exporter.png"

# Cleanup reused icons
rm --force "${tmpdir}/cache.png" "${tmpdir}/cloud.png" "${tmpdir}/prometheus-background.png" "${tmpdir}/prometheus-alone.png" "${tmpdir}/squid.png"

### Cleanup ###

rm --recursive --force "${tmpdir}"
unset tmpdir
