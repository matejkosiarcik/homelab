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
output_dir="$(git rev-parse --show-toplevel)/docs/diagrams/icons"

tmpdir=''
# shellcheck source=/dev/null
. "$(dirname "${0}")/.build-utils.sh"

# shellcheck disable=SC2034
default_image_size='256x256'
# shellcheck disable=SC2034
default_convert_options='magick -density 300 -background none -bordercolor transparent INPUT_FILE -resize RESOLUTION -density 300 OUTPUT_FILE'

prepare_output_dir "${output_dir}"

### Bash icon ###

convert_image_full "${input_dir}/gitman-repositories/bash-logo/assets/Logos/Icons/SVG/512x512_white.svg" "${output_dir}/bash.png"

### Dashboard Icons ###

convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/actual-budget.svg" "${output_dir}/actualbudget.png"
convert_image_full "${input_dir}/prebuild/prebudget.png" "${output_dir}/prebudget.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/adventure-log.svg" "${output_dir}/adventurelog.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/alma-linux.svg" "${output_dir}/almalinux.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/alpine-linux.svg" "${output_dir}/alpine.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/arch-linux.svg" "${output_dir}/archlinux.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/aws.svg" "${output_dir}/aws.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/azure.svg" "${output_dir}/azure.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/bentopdf.svg" "${output_dir}/bentopdf.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/beszel.svg" "${output_dir}/beszel.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/caddy.svg" "${output_dir}/caddy.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/centos.svg" "${output_dir}/centos.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/cloudflare.svg" "${output_dir}/cloudflare.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/couchdb.svg" "${output_dir}/couchdb.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/datadog.svg" "${output_dir}/datadog.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/dawarich.svg" "${output_dir}/dawarich.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/debian-linux.svg" "${output_dir}/debian.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/digital-ocean.svg" "${output_dir}/digitalocean.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/powerdns.png" "${output_dir}/dnsdist.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/donetick.svg" "${output_dir}/donetick.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/fedora.svg" "${output_dir}/fedora.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/files.svg" "${output_dir}/files.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/forgejo.svg" "${output_dir}/forgejo.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/filezilla.svg" "${output_dir}/filezilla.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/forgejo.png" "${output_dir}/forgejo.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/gentoo-linux.svg" "${output_dir}/gentoo.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/git.svg" "${output_dir}/git.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/gitea.svg" "${output_dir}/gitea.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/gitlab.svg" "${output_dir}/gitlab.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/glances.svg" "${output_dir}/glances.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/google-cloud-platform.svg" "${output_dir}/google-cloud.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/gotify.svg" "${output_dir}/gotify.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/grafana.svg" "${output_dir}/grafana.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/graylog.svg" "${output_dir}/graylog.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/headscale.svg" "${output_dir}/headscale.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/homepage.png" "${output_dir}/homepage.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/immich.svg" "${output_dir}/immich.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/jellystat-dark.svg" "${output_dir}/jellystat.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/jenkins.svg" "${output_dir}/jenkins.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/kali-linux.svg" "${output_dir}/kali.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/kiwix-light.svg" "${output_dir}/kiwix.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/koffan.png" "${output_dir}/koffan.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/linode.svg" "${output_dir}/linode.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/linux.svg" "${output_dir}/linux.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/linux-mint.svg" "${output_dir}/linuxmint.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/loki.svg" "${output_dir}/loki.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/lubelogger.png" "${output_dir}/lubelogger.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/apple-light.svg" "${output_dir}/macos.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/manjaro-linux.svg" "${output_dir}/manjaro.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/nagios.svg" "${output_dir}/nagios.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/netalertx.png" "${output_dir}/netalertx.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/netdata.svg" "${output_dir}/netdata.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/nexus.svg" "${output_dir}/nexus.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/nextcloud.svg" "${output_dir}/nextcloud.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/nexus.png" "${output_dir}/nexus.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/nginx.svg" "${output_dir}/nginx.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/nixos.svg" "${output_dir}/nixos.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/prometheus-node-exporter.svg" "${output_dir}/nodeexporter.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/nodejs.svg" "${output_dir}/nodejs.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/novnc.svg" "${output_dir}/novnc.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/npm.svg" "${output_dir}/npm.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/ntfy.svg" "${output_dir}/ntfy.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/opensearch.svg" "${output_dir}/opensearch.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/openspeedtest.svg" "${output_dir}/openspeedtest.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/opensuse.svg" "${output_dir}/opensuse.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/openwrt.svg" "${output_dir}/openwrt.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/opnsense.svg" "${output_dir}/opnsense.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/owncloud.svg" "${output_dir}/owncloud.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/owntracks.svg" "${output_dir}/owntracks.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/pagerduty.svg" "${output_dir}/pagerduty.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/pfsense-light.svg" "${output_dir}/pfsense.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/pi-alert.png" "${output_dir}/pialert.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/planka.svg" "${output_dir}/planka.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/podman.svg" "${output_dir}/podman.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/portainer.svg" "${output_dir}/portainer.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/postgres.svg" "${output_dir}/postgres.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/prunemate.svg" "${output_dir}/prunemate.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/rabbitmq.svg" "${output_dir}/rabbitmq.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/redhat-linux.svg" "${output_dir}/redhat.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/redis.svg" "${output_dir}/redis.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/rocky-linux.svg" "${output_dir}/rockylinux.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/samba-server.svg" "${output_dir}/samba.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/smokeping.png" "${output_dir}/smokeping.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/specifically-clementines.svg" "${output_dir}/specifically-clementines.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/png/statping.png" "${output_dir}/statping.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/tailscale-light.svg" "${output_dir}/tailscale.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/technitium.svg" "${output_dir}/technitium.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/teslamate-light.svg" "${output_dir}/teslamate.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/tinyauth.svg" "${output_dir}/tinyauth.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/ubuntu-linux.svg" "${output_dir}/ubuntu.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/unbound.svg" "${output_dir}/unbound.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/vaultwarden-light.svg" "${output_dir}/vaultwarden.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/vikunja.svg" "${output_dir}/vikunja.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/vultr.svg" "${output_dir}/vultr.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/wayland.svg" "${output_dir}/wayland.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/wikipedia-light.svg" "${output_dir}/wikipedia.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/windows-11.svg" "${output_dir}/windows.png"
convert_image_full "${input_dir}/gitman-repositories/dashboard-icons/svg/zabbix.svg" "${output_dir}/zabbix.png"

### Homer icons ###

convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/cadvisor.svg" "${output_dir}/cadvisor.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/changedetection.svg" "${output_dir}/changedetection.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/chrome.svg" "${output_dir}/chrome.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/png/chromium.png" "${output_dir}/chromium.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/png/azuredns.png" "${output_dir}/dns.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/png/docker-moby.png" "${output_dir}/docker.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/png/haproxy.png" "${output_dir}/haproxy.png"
convert_image_full "${input_dir}/other/stunnel.svg" "${output_dir}/stunnel.png"

convert_image_draft 'magick INPUT_FILE -resize 1000x1000 OUTPUT_FILE' "${input_dir}/gitman-repositories/homer-icons/png/docker-moby.png" "${tmpdir}/docker-sockguard-base.png"
convert_image_draft 'magick INPUT_FILE -resize 250x250 OUTPUT_FILE' "${input_dir}/other/ssl-certificate.png" "${tmpdir}/docker-sockguard-shield.png"
convert_image_draft_2 'magick INPUT_FILE1 INPUT_FILE2 -gravity SouthEast -geometry +0+0 -composite OUTPUT_FILE' "${tmpdir}/docker-sockguard-base.png" "${tmpdir}/docker-sockguard-shield.png" "${tmpdir}/docker-sockguard.png"
convert_image_full "${tmpdir}/docker-sockguard.png" "${output_dir}/docker-sockguard.png"
rm --force "${tmpdir}/docker-sockguard-base.png" "${tmpdir}/docker-sockguard-shield.png" "${tmpdir}/docker-sockguard.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/png/dozzle.png" "${output_dir}/dozzle.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/filebrowser.svg" "${output_dir}/filebrowser.png"
convert_image_draft 'magick -background none -bordercolor transparent INPUT_FILE -resize RESOLUTION -density 1200 -fill black -colorize 100% OUTPUT_FILE' "${input_dir}/gitman-repositories/homer-icons/svg/github.svg" "${tmpdir}/github.png"
convert_image_full "${tmpdir}/github.png" "${output_dir}/github.png"
rm --force "${tmpdir}/github.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/jellyfin.svg" "${output_dir}/jellyfin.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/minio.svg" "${output_dir}/minio.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/mongodb.svg" "${output_dir}/mongodb.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/png/motioneye.png" "${output_dir}/motioneye.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/prometheus.svg" "${output_dir}/prometheus.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/png/tp-link.png" "${output_dir}/tp-link.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/omada.svg" "${output_dir}/tp-link-omada.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/png/tvheadend.png" "${output_dir}/tvheadend.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/ubiquiti.svg" "${output_dir}/unifi.png"
convert_image_full "${input_dir}/gitman-repositories/homer-icons/svg/uptime-kuma.svg" "${output_dir}/uptimekuma.png"

convert_image_draft 'magick -background none -bordercolor transparent INPUT_FILE -resize RESOLUTION -density 300 -fill black -colorize 100% OUTPUT_FILE' "${input_dir}/gitman-repositories/homer-icons/svg/github.svg" "${tmpdir}/github.png"
convert_image_full "${tmpdir}/github.png" "${output_dir}/github.png"
rm -f "${tmpdir}/github.png"

### Kubernetes Icons ###

convert_image_full "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/job.svg" "${output_dir}/apps.png"
convert_image_full "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/cronjob.svg" "${output_dir}/cronjob.png"
convert_image_full "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/vol.svg" "${output_dir}/database.png"
convert_image_full "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/ing.svg" "${output_dir}/ingress.png"
convert_image_full "${input_dir}/gitman-repositories/kubernetes-community/icons/svg/resources/unlabeled/ns.svg" "${output_dir}/placeholder.png"

### Organizr Icons ###

convert_image_full "${input_dir}/gitman-repositories/organizr/plugins/images/tabs/healthchecks.png" "${output_dir}/healthchecks.png"
convert_image_full "${input_dir}/gitman-repositories/organizr/plugins/images/tabs/homeassistant.png" "${output_dir}/homeassistant.png"
convert_image_full "${input_dir}/gitman-repositories/organizr/plugins/images/tabs/pihole.png" "${output_dir}/pihole.png"
convert_image_full "${input_dir}/gitman-repositories/organizr/plugins/images/tabs/speedtest-icon.png" "${output_dir}/speedtesttracker.png"
convert_image_full "${input_dir}/gitman-repositories/organizr/plugins/images/tabs/unifi-protect.png" "${output_dir}/unifi-protect.png"

### OSA Icons ###

convert_image_full "${tmpdir}/13_05_osa_icons_svg/osa_cloud.svg" "${output_dir}/cloud.png"
convert_image_full "${tmpdir}/13_05_osa_icons_svg/osa_home.svg" "${output_dir}/home.png"
convert_image_full "${tmpdir}/13_05_osa_icons_svg/osa_awareness.svg" "${output_dir}/lightbulb.png"
convert_image_full "${tmpdir}/13_05_osa_icons_svg/osa_hub.svg" "${output_dir}/network.png"
convert_image_full "${tmpdir}/13_05_osa_icons_svg/osa_iPhone.svg" "${output_dir}/phone.png"
convert_image_full "${tmpdir}/13_05_osa_icons_svg/osa_device-usb.svg" "${output_dir}/usb.png"
convert_image_full "${tmpdir}/13_05_osa_icons_svg/osa_device-usb-wifi.svg" "${output_dir}/usb-wifi.png"

## VRT Icons ##

convert_image_draft 'perl -0pe "s~<g id=\"id3\">.+?</g>~~gms" <INPUT_FILE >OUTPUT_FILE' "${input_dir}/gitman-repositories/dia-vrt-sheets/SVG/VRT Energy Management/Single-phase Energy Meter (DIN).svg" "${tmpdir}/elecricity-meter.svg"
convert_image_full "${tmpdir}/elecricity-meter.svg" "${output_dir}/elecricity-meter.png"
rm --force "${tmpdir}/elecricity-meter.svg"

convert_image_draft 'perl -0pe "s~<g id=\"id3\">.+?</g>~~gms" <INPUT_FILE >OUTPUT_FILE' "${input_dir}/gitman-repositories/dia-vrt-sheets/SVG/VRT Clients & Peripherals/Laptop 3.svg" "${tmpdir}/notebook.svg"
convert_image_full "${tmpdir}/notebook.svg" "${output_dir}/notebook.png"
rm --force "${tmpdir}/notebook.svg"

convert_image_draft 'perl -0pe "s~<g id=\"id3\">.+?</g>~~gms" <INPUT_FILE >OUTPUT_FILE' "${input_dir}/gitman-repositories/dia-vrt-sheets/SVG/VRT Servers/Server Rack - Open.svg" "${tmpdir}/rack.svg"
convert_image_full "${tmpdir}/rack.svg" "${output_dir}/rack.png"
rm --force "${tmpdir}/rack.svg"

convert_image_draft 'perl -0pe "s~<g id=\"id3\">.+?</g>~~gms" <INPUT_FILE >OUTPUT_FILE' "${input_dir}/gitman-repositories/dia-vrt-sheets/SVG/VRT Networking & Communications/Router.svg" "${tmpdir}/router.svg"
convert_image_full "${tmpdir}/router.svg" "${output_dir}/router.png"
rm --force "${tmpdir}/router.svg"

convert_image_draft 'perl -0pe "s~<g id=\"id3\">.+?</g>~~gms" <INPUT_FILE >OUTPUT_FILE' "${input_dir}/gitman-repositories/dia-vrt-sheets/SVG/VRT Servers/Tower Server 1.svg" "${tmpdir}/server-big.svg"
convert_image_full "${tmpdir}/server-big.svg" "${output_dir}/server-big.png"
rm --force "${tmpdir}/server-big.svg"

convert_image_draft 'perl -0pe "s~<g id=\"id3\">.+?</g>~~gms" <INPUT_FILE >OUTPUT_FILE' "${input_dir}/gitman-repositories/dia-vrt-sheets/SVG/VRT Servers/Network Attached Storage 1.svg" "${tmpdir}/server-medium.svg"
convert_image_full "${tmpdir}/server-medium.svg" "${output_dir}/server-medium.png"
rm --force "${tmpdir}/server-medium.svg"

convert_image_draft 'perl -0pe "s~<g id=\"id3\">.+?</g>~~gms" <INPUT_FILE >OUTPUT_FILE' "${input_dir}/gitman-repositories/dia-vrt-sheets/SVG/VRT Networking & Communications/Dial-up Modem 1.svg" "${tmpdir}/server-mini.svg"
convert_image_full "${tmpdir}/server-mini.svg" "${output_dir}/server-mini.png"
rm --force "${tmpdir}/server-mini.svg"

convert_image_draft 'perl -0pe "s~<g id=\"id3\">.+?</g>~~gms" <INPUT_FILE >OUTPUT_FILE' "${input_dir}/gitman-repositories/dia-vrt-sheets/SVG/VRT Servers/Appliance 1.svg" "${tmpdir}/server-small.svg"
convert_image_full "${tmpdir}/server-small.svg" "${output_dir}/server-small.png"
rm --force "${tmpdir}/server-small.svg"

convert_image_draft 'perl -0pe "s~<g id=\"id3\">.+?</g>~~gms" <INPUT_FILE >OUTPUT_FILE' "${input_dir}/gitman-repositories/dia-vrt-sheets/SVG/VRT Networking & Communications/Dial-up Modem 2.svg" "${tmpdir}/set-top-box.svg"
convert_image_full "${tmpdir}/set-top-box.svg" "${output_dir}/set-top-box.png"
rm --force "${tmpdir}/set-top-box.svg"

convert_image_draft 'perl -0pe "s~<g id=\"id3\">.+?</g>~~gms" <INPUT_FILE >OUTPUT_FILE' "${input_dir}/gitman-repositories/dia-vrt-sheets/SVG/VRT Networking & Communications/Switch 2.svg" "${tmpdir}/switch.svg"
convert_image_full "${tmpdir}/switch.svg" "${output_dir}/switch.png"
rm --force "${tmpdir}/switch.svg"

convert_image_draft 'perl -0pe "s~<g id=\"id3\">.+?</g>~~gms" <INPUT_FILE >OUTPUT_FILE' "${input_dir}/gitman-repositories/dia-vrt-sheets/SVG/VRT Networking & Communications/Wireless Access Point 2.svg" "${tmpdir}/wifi-ap.svg"
convert_image_full "${tmpdir}/wifi-ap.svg" "${output_dir}/wifi-ap.png"
rm --force "${tmpdir}/wifi-ap.svg"

## Other Icons ###

convert_image_full "${tmpdir}/other/antenna.png" "${output_dir}/antenna.png"
convert_image_full "${tmpdir}/other/antennas.png" "${output_dir}/antennas.png"
convert_image_full "${tmpdir}/other/apache.svg" "${output_dir}/apache.png"
convert_image_full "${tmpdir}/other/api.png" "${output_dir}/api.png"
convert_image_full "${tmpdir}/other/automatic1111.png" "${output_dir}/automatic1111.png"
convert_image_full "${tmpdir}/other/button.png" "${output_dir}/button.png"
convert_image_full "${tmpdir}/other/crossroads.svg" "${output_dir}/crossroads.png"
convert_image_full "${tmpdir}/other/filesystem-watcher.svg" "${output_dir}/filesystem-watcher.png"
convert_image_full "${tmpdir}/other/freebsd.svg" "${output_dir}/freebsd.png"
convert_image_full "${tmpdir}/other/gatus.png" "${output_dir}/gatus.png"
convert_image_full "${tmpdir}/other/graphics-card.png" "${output_dir}/graphics-card.png"
convert_image_full "${tmpdir}/other/iot.png" "${output_dir}/iot.png"
convert_image_full "${tmpdir}/other/litestream-custom.svg" "${output_dir}/litestream.png"
convert_image_full "${tmpdir}/other/iot.png" "${output_dir}/localthings.png"
convert_image_full "${tmpdir}/other/ntp.png" "${output_dir}/ntp.png"
convert_image_full "${tmpdir}/other/odroid.png" "${output_dir}/odroid.png"
convert_image_full "${tmpdir}/other/old-tv.png" "${output_dir}/old-tv.png"
convert_image_full "${tmpdir}/other/open-router.png" "${output_dir}/open-router.png"
convert_image_draft 'magick -density 300 -background none INPUT_FILE -resize RESOLUTION -fill "#F2CA30" -colorize 100% OUTPUT_FILE' "${tmpdir}/other/openbsd.svg" "${tmpdir}/openbsd.png"
convert_image_full "${tmpdir}/openbsd.png" "${output_dir}/openbsd.png"
rm --force "${tmpdir}/openbsd.png"
convert_image_full "${tmpdir}/other/photos.png" "${output_dir}/photos.png"
convert_image_full "${tmpdir}/other/picture.png" "${output_dir}/picture.png"
convert_image_full "${tmpdir}/other/playwright.svg" "${output_dir}/playwright.png"
convert_image_full "${tmpdir}/other/raspberry-pi.svg" "${output_dir}/raspberry-pi.png"
convert_image_full "${tmpdir}/other/renovatebot.png" "${output_dir}/renovatebot.png"
convert_image_full "${tmpdir}/other/reportportal.svg" "${output_dir}/reportportal.png"
convert_image_full "${tmpdir}/other/runwisp.svg" "${output_dir}/runwisp.png"
convert_image_full "${tmpdir}/other/stable-diffusion.png" "${output_dir}/stable-diffusion.png"
convert_image_draft 'magick INPUT_FILE -fuzz 5% -transparent white OUTPUT_FILE' "${tmpdir}/other/tv.png" "${tmpdir}/tv.png"
convert_image_full "${tmpdir}/tv.png" "${output_dir}/tv.png"
convert_image_full "${tmpdir}/other/vnc.png" "${output_dir}/vnc.png"
convert_image_full "${tmpdir}/other/webcamera.png" "${output_dir}/webcamera.png"
convert_image_full "${tmpdir}/other/websupport.png" "${output_dir}/websupport.png"
convert_image_full "${tmpdir}/other/wiktionary.svg" "${output_dir}/wiktionary.png"
convert_image_full "${tmpdir}/other/windshift.svg" "${output_dir}/windshift.png"
convert_image_full "${tmpdir}/other/www.png" "${output_dir}/www.png"

### Prebuild ###

# General prebuilds
convert_image_full "${input_dir}/prebuild/apt-cache.png" "${output_dir}/apt-cacher-ng.png"
convert_image_full "${input_dir}/prebuild/backup-script.png" "${output_dir}/backup-script.png"
convert_image_full "${input_dir}/prebuild/certificator.png" "${output_dir}/certificator.png"
convert_image_full "${input_dir}/prebuild/docker-registry.png" "${output_dir}/docker-registry.png"
convert_image_full "${input_dir}/prebuild/dockerstats.png" "${output_dir}/dockerstats.png"
convert_image_full "${input_dir}/prebuild/dozzleagent.png" "${output_dir}/dozzleagent.png"
convert_image_full "${input_dir}/prebuild/dozzleagents.png" "${output_dir}/dozzleagents.png"
convert_image_full "${input_dir}/prebuild/gitcache.png" "${output_dir}/gitcache.png"
convert_image_full "${input_dir}/prebuild/npmcache.png" "${output_dir}/npmcache.png"
convert_image_full "${input_dir}/prebuild/personal-devices.png" "${output_dir}/personal-devices.png"
convert_image_full "${input_dir}/prebuild/public-dns.png" "${output_dir}/public-dns.png"
convert_image_full "${input_dir}/prebuild/renovatebot-cronjob.png" "${output_dir}/renovatebot-cronjob.png"
convert_image_full "${input_dir}/prebuild/reportportal-migrations.png" "${output_dir}/reportportal-migrations.png"
convert_image_full "${input_dir}/prebuild/servers.png" "${output_dir}/servers.png"
convert_image_full "${input_dir}/prebuild/smart-home-devices.png" "${output_dir}/smart-home-devices.png"
convert_image_full "${input_dir}/prebuild/squid.png" "${output_dir}/squid.png"
convert_image_full "${input_dir}/prebuild/unbound-blackhole.png" "${output_dir}/unbound-blackhole.png"

# Custom background icons
convert_image_full "${input_dir}/prebuild/dwservice.png" "${output_dir}/dwservice.png"
convert_image_full "${input_dir}/prebuild/lets-encrypt.png" "${output_dir}/lets-encrypt.png"
convert_image_full "${input_dir}/prebuild/libretranslate.png" "${output_dir}/libretranslate.png"
convert_image_full "${input_dir}/prebuild/ollama.png" "${output_dir}/ollama.png"
convert_image_full "${input_dir}/prebuild/openwebui.png" "${output_dir}/openwebui.png"
convert_image_full "${input_dir}/prebuild/smtp4dev.png" "${output_dir}/smtp4dev.png"

# Remote repositories
convert_image_full "${input_dir}/prebuild/apt-cloud.png" "${output_dir}/apt-cloud.png"
convert_image_full "${input_dir}/prebuild/docker-cloud.png" "${output_dir}/docker-cloud.png"
convert_image_full "${input_dir}/prebuild/git-cloud.png" "${output_dir}/git-cloud.png"
convert_image_full "${input_dir}/prebuild/npm-cloud.png" "${output_dir}/npm-cloud.png"
convert_image_full "${input_dir}/prebuild/pypi-cloud.png" "${output_dir}/pypi-cloud.png"
convert_image_full "${input_dir}/prebuild/rubygems-cloud.png" "${output_dir}/rubygems-cloud.png"

# Prometheus exporters
convert_image_full "${input_dir}/prebuild/apache-prometheus-exporter.png" "${output_dir}/apache-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/btrfs-prometheus-exporter.png" "${output_dir}/btrfs-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/cassandra-prometheus-exporter.png" "${output_dir}/cassandra-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/ceph-prometheus-exporter.png" "${output_dir}/ceph-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/clickhouse-prometheus-exporter.png" "${output_dir}/clickhouse-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/couchdb-prometheus-exporter.png" "${output_dir}/couchdb-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/duckdb-prometheus-exporter.png" "${output_dir}/duckdb-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/dynamodb-prometheus-exporter.png" "${output_dir}/dynamodb-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/elasticsearch-prometheus-exporter.png" "${output_dir}/elasticsearch-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/etcd-prometheus-exporter.png" "${output_dir}/etcd-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/filesystem-prometheus-exporter.png" "${output_dir}/filesystem-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/garage-prometheus-exporter.png" "${output_dir}/garage-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/influxdb-prometheus-exporter.png" "${output_dir}/influxdb-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/mariadb-prometheus-exporter.png" "${output_dir}/mariadb-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/memcached-prometheus-exporter.png" "${output_dir}/memcached-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/minio-prometheus-exporter.png" "${output_dir}/minio-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/mongodb-prometheus-exporter.png" "${output_dir}/mongodb-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/mssql-prometheus-exporter.png" "${output_dir}/mssql-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/mysql-prometheus-exporter.png" "${output_dir}/mysql-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/neo4j-prometheus-exporter.png" "${output_dir}/neo4j-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/opensearch-prometheus-exporter.png" "${output_dir}/opensearch-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/oracle-prometheus-exporter.png" "${output_dir}/oracle-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/pihole-prometheus-exporter.png" "${output_dir}/pihole-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/postgis-prometheus-exporter.png" "${output_dir}/postgis-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/postgres-prometheus-exporter.png" "${output_dir}/postgres-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/redis-prometheus-exporter.png" "${output_dir}/redis-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/s3-prometheus-exporter.png" "${output_dir}/s3-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/seaweedfs-prometheus-exporter.png" "${output_dir}/seaweedfs-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/sql-prometheus-exporter.png" "${output_dir}/sql-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/sqlite-prometheus-exporter.png" "${output_dir}/sqlite-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/squid-prometheus-exporter.png" "${output_dir}/squid-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/supabase-prometheus-exporter.png" "${output_dir}/supabase-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/valkey-prometheus-exporter.png" "${output_dir}/valkey-prometheus-exporter.png"
convert_image_full "${input_dir}/prebuild/zfs-prometheus-exporter.png" "${output_dir}/zfs-prometheus-exporter.png"

### Cleanup ###

rm --recursive --force "${tmpdir}"
unset tmpdir
