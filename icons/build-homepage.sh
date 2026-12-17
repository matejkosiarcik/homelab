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
output_dir="$(git rev-parse --show-toplevel)/docker-images/homepage/app/icons"

tmpdir=''
# shellcheck source=/dev/null
. "$(dirname "${0}")/.build-utils.sh"

# shellcheck disable=SC2034
default_image_size='128x128'
# shellcheck disable=SC2034
default_convert_options='magick -density 300 -background none -bordercolor transparent INPUT_FILE -resize 126x126 -density 300 -border 1 OUTPUT_FILE'

prepare_output_dir "${output_dir}"

### Dashboard Icons ###

convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/actual-budget.svg" "${output_dir}/actualbudget.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/adventure-log.svg" "${output_dir}/adventurelog.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/alma-linux.svg" "${output_dir}/almalinux.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/alpine-linux.svg" "${output_dir}/alpine.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/arch-linux.svg" "${output_dir}/archlinux.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/bentopdf.svg" "${output_dir}/bentopdf.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/beszel.svg" "${output_dir}/beszel.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/centos.svg" "${output_dir}/centos.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/dawarich.svg" "${output_dir}/dawarich.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/debian-linux.svg" "${output_dir}/debian.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/powerdns.png" "${output_dir}/dnsdist.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/donetick.svg" "${output_dir}/donetick.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/fedora.svg" "${output_dir}/fedora.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/files.svg" "${output_dir}/files.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/forgejo.svg" "${output_dir}/forgejo.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/gentoo-linux.svg" "${output_dir}/gentoo.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/gitea.svg" "${output_dir}/gitea.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/gitlab.svg" "${output_dir}/gitlab.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/glances.svg" "${output_dir}/glances.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/gotify.svg" "${output_dir}/gotify.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/grafana.svg" "${output_dir}/grafana.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/graylog.svg" "${output_dir}/graylog.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/headscale.svg" "${output_dir}/headscale.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/homepage.png" "${output_dir}/homepage.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/immich.svg" "${output_dir}/immich.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/jellystat-dark.svg" "${output_dir}/jellystat.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/jenkins.svg" "${output_dir}/jenkins.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/kali-linux.svg" "${output_dir}/kali.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/koffan.png" "${output_dir}/koffan.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/linux.svg" "${output_dir}/linux.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/linux-mint.svg" "${output_dir}/linuxmint.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/loki.svg" "${output_dir}/loki.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/lubelogger.png" "${output_dir}/lubelogger.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/apple-light.svg" "${output_dir}/macos.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/manjaro-linux.svg" "${output_dir}/manjaro.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/netalertx.png" "${output_dir}/netalertx.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/nexus.svg" "${output_dir}/nexus.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/netdata.svg" "${output_dir}/netdata.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/nextcloud.svg" "${output_dir}/nextcloud.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/nexus.png" "${output_dir}/nexus.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/nixos.svg" "${output_dir}/nixos.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/prometheus-node-exporter.svg" "${output_dir}/nodeexporter.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/ntfy.svg" "${output_dir}/ntfy.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/openspeedtest.svg" "${output_dir}/openspeedtest.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/opensuse.svg" "${output_dir}/opensuse.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/openwrt.svg" "${output_dir}/openwrt.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/opnsense.svg" "${output_dir}/opnsense.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/owncloud.svg" "${output_dir}/owncloud.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/owntracks.svg" "${output_dir}/owntracks.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/pfsense-light.svg" "${output_dir}/pfsense.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/pi-alert.png" "${output_dir}/pialert.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/planka.svg" "${output_dir}/planka.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/portainer.svg" "${output_dir}/portainer.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/prunemate.svg" "${output_dir}/prunemate.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/pushover.png" "${output_dir}/pushover.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/redhat-linux.svg" "${output_dir}/redhat.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/rocky-linux.svg" "${output_dir}/rockylinux.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/samba-server.svg" "${output_dir}/samba.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/smokeping.png" "${output_dir}/smokeping.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/specifically-clementines.svg" "${output_dir}/specifically-clementines.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/statping.png" "${output_dir}/statping.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/tailscale-light.svg" "${output_dir}/tailscale.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/technitium.svg" "${output_dir}/technitium.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/teslamate-light.svg" "${output_dir}/teslamate.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/ubuntu-linux.svg" "${output_dir}/ubuntu.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/unbound.svg" "${output_dir}/unbound.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/vaultwarden-light.svg" "${output_dir}/vaultwarden.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/vikunja.svg" "${output_dir}/vikunja.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/novnc.svg" "${output_dir}/vnc.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/wikipedia-light.svg" "${output_dir}/wikipedia.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/windows-11.svg" "${output_dir}/windows.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/zabbix.svg" "${output_dir}/zabbix.png"

### Homer icons ###

convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/apple-retro.svg" "${output_dir}/apple.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/cadvisor.svg" "${output_dir}/cadvisor.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/changedetection.svg" "${output_dir}/changedetection.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/png/docker-moby.png" "${output_dir}/docker.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/png/dozzle.png" "${output_dir}/dozzle.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/filebrowser.svg" "${output_dir}/filebrowser.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/jellyfin.svg" "${output_dir}/jellyfin.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/minio.svg" "${output_dir}/minio.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/png/motioneye.png" "${output_dir}/motioneye.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/prometheus.svg" "${output_dir}/prometheus.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/png/tp-link.png" "${output_dir}/tp-link.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/png/omada.png" "${output_dir}/tp-link-omada.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/png/tvheadend.png" "${output_dir}/tvheadend.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/ubiquiti.svg" "${output_dir}/unifi.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/uptime-kuma.svg" "${output_dir}/uptimekuma.png"

### Kubernetes Icons ###

convert_image_full "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/ns.svg" "${output_dir}/placeholder.png"

### Organizr Icons ###

convert_image_full "${input_dir}/gitman-repositories/organizr/plugins/images/tabs/healthchecks.png" "${output_dir}/healthchecks.png"
convert_image_full "${input_dir}/gitman-repositories/organizr/plugins/images/tabs/homeassistant.png" "${output_dir}/homeassistant.png"
convert_image_full "${input_dir}/gitman-repositories/organizr/plugins/images/tabs/pihole.png" "${output_dir}/pihole.png"
convert_image_full "${input_dir}/gitman-repositories/organizr/plugins/images/tabs/speedtest-icon.png" "${output_dir}/speedtest.png"

### OSA Icons ###

convert_image_full "${tmpdir}/13_05_osa_icons_svg/osa_awareness.svg" "${output_dir}/lightbulb.png"
convert_image_full "${tmpdir}/13_05_osa_icons_svg/osa_wireless_network.svg" "${output_dir}/wifi-ap.png"

### VRT Icons ###

convert_image_full "${input_dir}/gitman-repositories/dia-vrt-sheets/SVG/VRT Networking & Communications/Router.svg" "${output_dir}/router.png"
convert_image_full "${input_dir}/gitman-repositories/dia-vrt-sheets/SVG/VRT Networking & Communications/Switch 2.svg" "${output_dir}/switch.png"

### Other Icons ###

convert_image_full "${tmpdir}/other/antennas.png" "${output_dir}/antennas.png"
convert_image_full "${tmpdir}/other/automatic1111.png" "${output_dir}/automatic1111.png"
convert_image_full "${tmpdir}/other/crossroads.svg" "${output_dir}/crossroads.png"
convert_image_full "${tmpdir}/other/freebsd.svg" "${output_dir}/freebsd.png"
convert_image_full "${tmpdir}/other/gatus.png" "${output_dir}/gatus.png"
convert_image_full "${tmpdir}/other/iot.png" "${output_dir}/localthings.png"
convert_image_full "${tmpdir}/other/odroid.png" "${output_dir}/odroid.png"
convert_image_draft 'magick -density 300 -background none INPUT_FILE -resize RESOLUTION -fill "#F2CA30" -colorize 100% OUTPUT_FILE' "${tmpdir}/other/openbsd.svg" "${tmpdir}/openbsd.png"
convert_image_full "${tmpdir}/openbsd.png" "${output_dir}/openbsd.png"
rm --force "${tmpdir}/openbsd.png"
convert_image_full "${tmpdir}/other/raspberry-pi.svg" "${output_dir}/raspberry-pi.png"
convert_image_full "${tmpdir}/other/renovatebot.png" "${output_dir}/renovatebot.png"
convert_image_full "${tmpdir}/other/reportportal.svg" "${output_dir}/reportportal.png"
convert_image_full "${tmpdir}/other/smtp4dev-custom.png" "${output_dir}/smtp4dev.png"
convert_image_full "${tmpdir}/other/squid.jpg" "${output_dir}/squid.jpg"
convert_image_full "${tmpdir}/other/stable-diffusion.png" "${output_dir}/stable-diffusion.png"
convert_image_full "${tmpdir}/other/upc.svg" "${output_dir}/upc.png"
convert_image_full "${tmpdir}/other/wiktionary.svg" "${output_dir}/wiktionary.png"
convert_image_full "${tmpdir}/other/windshift.svg" "${output_dir}/windshift.png"

### Prebuild Icons ###

convert_image_full "${input_dir}/prebuild/apt-cache.png" "${output_dir}/apt-cacher-ng.png"
convert_image_full "${input_dir}/prebuild/dockerstats.png" "${output_dir}/dockerstats.png"
convert_image_full "${input_dir}/prebuild/dozzleagent.png" "${output_dir}/dozzleagent.png"
convert_image_full "${input_dir}/prebuild/gitcache.png" "${output_dir}/gitcache.png"
convert_image_full "${input_dir}/prebuild/lets-encrypt.png" "${output_dir}/lets-encrypt.png"
convert_image_full "${input_dir}/prebuild/libretranslate.png" "${output_dir}/libretranslate.png"
convert_image_full "${input_dir}/prebuild/npmcache.png" "${output_dir}/npmcache.png"
convert_image_full "${input_dir}/prebuild/ollama.png" "${output_dir}/ollama.png"
convert_image_full "${input_dir}/prebuild/openwebui.png" "${output_dir}/openwebui.png"
convert_image_full "${input_dir}/prebuild/prebudget.png" "${output_dir}/prebudget.png"
convert_image_full "${input_dir}/prebuild/unbound-blackhole.png" "${output_dir}/unbound-blackhole.png"

### Crossroad ###

output_dir="$(git rev-parse --show-toplevel)/docker-images/crossroad/app/icons/dockerstats"
prepare_output_dir "${output_dir}"
convert_image_full "${input_dir}/prebuild/dockerstats.png" "${output_dir}/dockerstats.png"

output_dir="$(git rev-parse --show-toplevel)/docker-images/crossroad/app/icons/dozzleagent"
prepare_output_dir "${output_dir}"
convert_image_full "${input_dir}/prebuild/dozzleagent.png" "${output_dir}/dozzleagent.png"

output_dir="$(git rev-parse --show-toplevel)/docker-images/crossroad/app/icons/gatus"
prepare_output_dir "${output_dir}"
convert_image_full "${input_dir}/other/gatus.png" "${output_dir}/gatus.png"

output_dir="$(git rev-parse --show-toplevel)/docker-images/crossroad/app/icons/kiwix"
prepare_output_dir "${output_dir}"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/kiwix.svg" "${output_dir}/kiwix.png"

output_dir="$(git rev-parse --show-toplevel)/docker-images/crossroad/app/icons/nodeexporter"
prepare_output_dir "${output_dir}"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/prometheus-node-exporter.svg" "${output_dir}/nodeexporter.png"

output_dir="$(git rev-parse --show-toplevel)/docker-images/crossroad/app/icons/pihole"
prepare_output_dir "${output_dir}"
convert_image_full "${input_dir}/gitman-repositories/organizr/plugins/images/tabs/pihole.png" "${output_dir}/pihole.png"

output_dir="$(git rev-parse --show-toplevel)/docker-images/crossroad/app/icons/placeholder"
prepare_output_dir "${output_dir}"
convert_image_full "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/ns.svg" "${output_dir}/placeholder.png"

output_dir="$(git rev-parse --show-toplevel)/docker-images/crossroad/app/icons/unbound"
prepare_output_dir "${output_dir}"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/unbound.svg" "${output_dir}/unbound.png"
convert_image_full "${input_dir}/prebuild/unbound-blackhole.png" "${output_dir}/unbound-blackhole.png"

output_dir="$(git rev-parse --show-toplevel)/docker-images/crossroad/app/icons/uptimekuma"
prepare_output_dir "${output_dir}"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/uptime-kuma.svg" "${output_dir}/uptimekuma.png"

output_dir="$(git rev-parse --show-toplevel)/docker-images/crossroad/app/icons/vnc"
prepare_output_dir "${output_dir}"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/novnc.svg" "${output_dir}/vnc.png"

### Cleanup ###

rm --recursive --force "${tmpdir}"
unset tmpdir
