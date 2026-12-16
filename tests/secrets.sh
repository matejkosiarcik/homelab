#!/bin/sh
set -euf

# Prefer GNU rm when it is installed with a separate executable name
if command -v grm >'/dev/null' 2>&1; then
    rm() {
        command grm "$@"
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

cd "$(dirname "${0}")"
git_root_dir="$(git rev-parse --show-toplevel)"

if [ "${BW_SESSION-}" = '' ]; then
    log ERROR 'You must set BW_SESSION env variable before calling this script.'
    exit 1
fi

# Set SOPS decryption key file
SOPS_AGE_KEY_FILE="${git_root_dir}/secrets/key.txt"
export SOPS_AGE_KEY_FILE

load_secret() {
    # ${1} - yq query

    if [ "${#}" -lt 1 ]; then
        log ERROR "$(printf 'Missing arguments for load_secret() function, got: %s' "${#}")"
        exit 1
    fi

    secret="$(sops --decrypt --config "${git_root_dir}/secrets/.sops.yml" "${git_root_dir}/secrets/secrets.enc.yml" | yq -r "${1}")"
    if [ "${secret}" = '' ] || [ "${secret}" = 'null' ] || [ "${secret}" = 'undefined' ]; then
        log ERROR "$(printf 'Could not load secret "%s"' "${1}")"
        exit 1
    fi

    printf '%s\n' "${secret}"
}

rm --force './.secrets.env'

{
    set -euf

    printf 'ACTUALBUDGET__ADMIN_PASSWORD=%s\n' "$(load_secret '.actualbudget.app.admin_user')"
    printf 'ACTUALBUDGET__ENCRYPTION_PASSWORD=%s\n' "$(load_secret '.actualbudget.app.encryption_key')"
    printf 'ACTUALBUDGET__SYNC_ID=%s\n' "$(load_secret '.actualbudget.app.sync_id')"
    printf 'ACTUALBUDGET__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.actualbudget.apache.status_user')"
    printf 'ACTUALBUDGET__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.actualbudget.apache.prometheus_user')"

    printf 'ADVENTURELOG__MONIKA_PASSWORD=%s\n' "$(load_secret '.adventurelog.app.monika_user')"
    printf 'ADVENTURELOG__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.adventurelog.app.homelab_test_user')"
    printf 'ADVENTURELOG__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.adventurelog.apache.status_user')"
    printf 'ADVENTURELOG__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.adventurelog.apache.prometheus_user')"
    printf 'ADVENTURELOG_BACKEND__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.adventurelog.apache.status_user')"
    printf 'ADVENTURELOG_BACKEND__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.adventurelog.apache.prometheus_user')"

    printf 'BENTOPDF__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.bentopdf.apache.status_user')"
    printf 'BENTOPDF__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.bentopdf.apache.prometheus_user')"

    printf 'TAILSCALE__MATEJ_PASSWORD=%s\n' "$(load_secret '.tailscale.app.matej_user')"
    printf 'TAILSCALE__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.tailscale.app.homelab_viewer_user')"
    printf 'TAILSCALE__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.tailscale.app.homelab_test_user')"
    printf 'TAILSCALE__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.tailscale.app.prometheus_user')"
    printf 'TAILSCALE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.tailscale.apache.status_user')"
    printf 'TAILSCALE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.tailscale.apache.prometheus_user')"

    printf 'CERTBOT__MATEJ_PASSWORD=%s\n' "$(load_secret '.certbot.app.matej_user')"
    printf 'CERTBOT__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.certbot.app.homelab_viewer_user')"
    printf 'CERTBOT__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.certbot.app.homelab_test_user')"
    printf 'CERTBOT__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.certbot.apache.status_user')"
    printf 'CERTBOT__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.certbot.apache.prometheus_user')"

    printf 'CHANGEDETECTION__ADMIN_PASSWORD=%s\n' "$(load_secret '.changedetection.app.admin_user')"
    printf 'CHANGEDETECTION__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.changedetection.apache.status_user')"
    printf 'CHANGEDETECTION__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.changedetection.apache.prometheus_user')"

    printf 'DATA__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.samba_data.app.prometheus_user')"
    printf 'DATA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.samba_data.apache.status_user')"
    printf 'DATA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.samba_data.apache.prometheus_user')"

    printf 'DAWARICH__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.dawarich.app.homelab_test_user')"
    printf 'DAWARICH__MATEJ_API_KEY=%s\n' "$(load_secret '.dawarich.app.matej_api_key')"
    printf 'DAWARICH__MATEJ_PASSWORD=%s\n' "$(load_secret '.dawarich.app.matej_user')"
    printf 'DAWARICH__REDIS_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dawarich.redis.prometheus_user')"
    printf 'DAWARICH__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dawarich.apache.status_user')"
    printf 'DAWARICH__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dawarich.apache.prometheus_user')"
    printf 'DAWARICH__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dawarich.app.prometheus_user')"

    printf 'DOCKERCACHE_DOCKERHUB__REDIS_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockercache_dockerhub.redis.prometheus_user')"
    printf 'DOCKERCACHE_DOCKERHUB__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dockercache_dockerhub.apache.status_user')"
    printf 'DOCKERCACHE_DOCKERHUB__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockercache_dockerhub.apache.prometheus_user')"

    printf 'DOCKERSTATS__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_dockerstats.apache.status_user')"
    printf 'DOCKERSTATS__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_dockerstats.apache.prometheus_user')"

    printf 'DOCKERSTATS_ODROID_H3__MATEJ_PASSWORD=%s\n' "$(load_secret .'dockerstats_odroid_h3.app.matej_user')"
    printf 'DOCKERSTATS_ODROID_H3__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret .'dockerstats_odroid_h3.app.homelab_viewer_user')"
    printf 'DOCKERSTATS_ODROID_H3__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret .'dockerstats_odroid_h3.app.homelab_test_user')"
    printf 'DOCKERSTATS_ODROID_H3__PROMETHEUS_PASSWORD=%s\n' "$(load_secret .'dockerstats_odroid_h3.app.prometheus_user')"
    printf 'DOCKERSTATS_ODROID_H3__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h3.docker_sockguard.prometheus_user')"
    printf 'DOCKERSTATS_ODROID_H3__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret .'dockerstats_odroid_h3.apache.status_user')"
    printf 'DOCKERSTATS_ODROID_H3__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret .'dockerstats_odroid_h3.apache.prometheus_user')"

    printf 'DOCKERSTATS_ODROID_H4_ULTRA__MATEJ_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h4_ultra.app.matej_user')"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h4_ultra.app.homelab_viewer_user')"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h4_ultra.app.homelab_test_user')"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h4_ultra.app.prometheus_user')"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h4_ultra.docker_sockguard.prometheus_user')"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h4_ultra.apache.status_user')"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h4_ultra.apache.prometheus_user')"

    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__MATEJ_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.app.matej_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.app.homelab_viewer_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.app.homelab_test_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.app.prometheus_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.docker_sockguard.prometheus_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.apache.status_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.apache.prometheus_user')"

    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__MATEJ_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.app.matej_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.app.homelab_viewer_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.app.homelab_test_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.app.prometheus_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.docker_sockguard.prometheus_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.apache.status_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.apache.prometheus_user')"

    printf 'DOZZLEAGENT__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_dozzleagent.apache.status_user')"
    printf 'DOZZLEAGENT__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_dozzleagent.apache.prometheus_user')"

    printf 'DOZZLEAGENT_ODROID_H3__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_odroid_h3.docker_sockguard.prometheus_user')"
    printf 'DOZZLEAGENT_ODROID_H3__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_odroid_h3.apache.status_user')"
    printf 'DOZZLEAGENT_ODROID_H3__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_odroid_h3.apache.prometheus_user')"

    printf 'DOZZLEAGENT_ODROID_H4_ULTRA__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_odroid_h4_ultra.docker_sockguard.prometheus_user')"
    printf 'DOZZLEAGENT_ODROID_H4_ULTRA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_odroid_h4_ultra.apache.status_user')"
    printf 'DOZZLEAGENT_ODROID_H4_ULTRA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_odroid_h4_ultra.apache.prometheus_user')"

    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_2G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_2g.docker_sockguard.prometheus_user')"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_2G__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_2g.apache.status_user')"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_2G__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_2g.apache.prometheus_user')"

    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_4G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_4g.docker_sockguard.prometheus_user')"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_4G__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_4g.apache.status_user')"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_4g.apache.prometheus_user')"

    printf 'DONETICK__MATEJ_PASSWORD=%s\n' "$(load_secret '.donetick.app.matej_user')"
    printf 'DONETICK__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.donetick.apache.status_user')"
    printf 'DONETICK__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.donetick.apache.prometheus_user')"

    printf 'DOZZLE__MATEJ_PASSWORD=%s\n' "$(load_secret '.dozzle.app.matej_user')"
    printf 'DOZZLE__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.dozzle.app.homelab_test_user')"
    printf 'DOZZLE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dozzle.apache.status_user')"
    printf 'DOZZLE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzle.apache.prometheus_user')"

    printf 'GATUS__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_gatus.apache.status_user')"
    printf 'GATUS__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_gatus.apache.prometheus_user')"

    printf 'GATUS_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.gatus_1.app.matej_user')"
    printf 'GATUS_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.gatus_1.app.homelab_viewer_user')"
    printf 'GATUS_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.gatus_1.app.homelab_test_user')"
    printf 'GATUS_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.gatus_1.app.prometheus_user')"
    printf 'GATUS_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.gatus_1.apache.status_user')"
    printf 'GATUS_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.gatus_1.apache.prometheus_user')"

    printf 'GATUS_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.gatus_2.app.matej_user')"
    printf 'GATUS_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.gatus_2.app.homelab_viewer_user')"
    printf 'GATUS_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.gatus_2.app.homelab_test_user')"
    printf 'GATUS_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.gatus_2.app.prometheus_user')"
    printf 'GATUS_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.gatus_2.apache.status_user')"
    printf 'GATUS_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.gatus_2.apache.prometheus_user')"

    printf 'GITCACHE_GITHUB__REDIS_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.gitcache_github.redis.prometheus_user')"
    printf 'GITCACHE_GITHUB__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.gitcache_github.apache.status_user')"
    printf 'GITCACHE_GITHUB__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.gitcache_github.apache.prometheus_user')"

    printf 'GOTIFY__MATEJ_PASSWORD=%s\n' "$(load_secret '.gotify.app.matej_user')"
    printf 'GOTIFY__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.gotify.app.homelab_test_user')"
    printf 'GOTIFY__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.gotify.apache.status_user')"
    printf 'GOTIFY__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.gotify.apache.prometheus_user')"

    printf 'GRAFANA__MATEJ_PASSWORD=%s\n' "$(load_secret '.grafana.app.matej_user')"
    printf 'GRAFANA__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.grafana.app.homelab_viewer_user')"
    printf 'GRAFANA__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.grafana.app.homelab_test_user')"
    printf 'GRAFANA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.grafana.apache.status_user')"
    printf 'GRAFANA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.grafana.apache.prometheus_user')"

    printf 'HEALTHCHECKS__MATEJ_PASSWORD=%s\n' "$(load_secret '.healthchecks.app.matej_user')"
    printf 'HEALTHCHECKS__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.healthchecks.app.homelab_test_user')"
    printf 'HEALTHCHECKS__API_KEY_READONLY=%s\n' "$(load_secret '.healthchecks.app.api_key_readonly')"
    printf 'HEALTHCHECKS__API_KEY_READWRITE=%s\n' "$(load_secret '.healthchecks.app.api_key_readwrite')"
    printf 'HEALTHCHECKS__PING_KEY=%s\n' "$(load_secret '.healthchecks.app.ping_key')"
    printf 'HEALTHCHECKS__PROMETHEUS_PROJECT=%s\n' "$(load_secret '.healthchecks.app.project_id')"
    printf 'HEALTHCHECKS__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.healthchecks.apache.status_user')"
    printf 'HEALTHCHECKS__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.healthchecks.apache.prometheus_user')"

    printf 'HOMEASSISTANT__MATEJ_PASSWORD=%s\n' "$(load_secret '.homeassistant.app.matej_user')"
    printf 'HOMEASSISTANT__HOMELAB_ADMIN_PASSWORD=%s\n' "$(load_secret '.homeassistant.app.homelab_admin_user')"
    printf 'HOMEASSISTANT__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.homeassistant.app.homelab_viewer_user')"
    printf 'HOMEASSISTANT__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.homeassistant.app.homelab_test_user')"
    printf 'HOMEASSISTANT__PROMETHEUS_BEARER_TOKEN=%s\n' "$(load_secret '.homeassistant.app.homelab_viewer_api_key')"
    printf 'HOMEASSISTANT__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.homeassistant.apache.status_user')"
    printf 'HOMEASSISTANT__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.homeassistant.apache.prometheus_user')"

    printf 'HOMEPAGE__ADMIN_PASSWORD=%s\n' "$(load_secret '.homepage.app.admin_user')"
    printf 'HOMEPAGE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.homepage.apache.status_user')"
    printf 'HOMEPAGE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.homepage.apache.prometheus_user')"

    printf 'JELLYFIN__MATEJ_PASSWORD=%s\n' "$(load_secret '.jellyfin.app.matej_user')"
    printf 'JELLYFIN__MONIKA_PASSWORD=%s\n' "$(load_secret '.jellyfin.app.monika_user')"
    printf 'JELLYFIN__HOMELAB_ADMIN_PASSWORD=%s\n' "$(load_secret '.jellyfin.app.homelab_admin_user')"
    printf 'JELLYFIN__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.jellyfin.app.homelab_test_user')"
    printf 'JELLYFIN__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.jellyfin.app.prometheus_user')"
    printf 'JELLYFIN__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.jellyfin.apache.status_user')"
    printf 'JELLYFIN__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.jellyfin.apache.prometheus_user')"

    printf 'KIWIX__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_kiwix.apache.status_user')"
    printf 'KIWIX__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_kiwix.apache.prometheus_user')"

    printf 'KOFFAN__APP_PASSWORD=%s\n' "$(load_secret '.koffan.app.admin_user')"
    printf 'KOFFAN__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.koffan.apache.status_user')"
    printf 'KOFFAN__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.koffan.apache.prometheus_user')"

    printf 'LIBRETRANSLATE__MATEJ_PASSWORD=%s\n' "$(load_secret '.libretranslate.app.matej_user')"
    printf 'LIBRETRANSLATE__MONIKA_PASSWORD=%s\n' "$(load_secret '.libretranslate.app.monika_user')"
    printf 'LIBRETRANSLATE__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.libretranslate.app.homelab_viewer_user')"
    printf 'LIBRETRANSLATE__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.libretranslate.app.homelab_test_user')"
    printf 'LIBRETRANSLATE__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.libretranslate.app.prometheus_user')"
    printf 'LIBRETRANSLATE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.libretranslate.apache.status_user')"
    printf 'LIBRETRANSLATE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.libretranslate.apache.prometheus_user')"

    printf 'MINIO__MATEJ_PASSWORD=%s\n' "$(load_secret '.minio.app.matej_user')"
    printf 'MINIO__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.minio.app.homelab_viewer_user')"
    printf 'MINIO__HOMELAB_WRITER_PASSWORD=%s\n' "$(load_secret '.minio.app.homelab_writer_user')"
    printf 'MINIO__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.minio.app.homelab_test_user')"
    printf 'MINIO__PROMETHEUS_BEARER_TOKEN=%s\n' "$(load_secret '.minio.app.prometheus_token')"
    printf 'MINIO__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.minio.apache.status_user')"
    printf 'MINIO__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.minio.apache.prometheus_user')"
    printf 'MINIO_CONSOLE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.minio.apache.status_user')"
    printf 'MINIO_CONSOLE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.minio.apache.prometheus_user')"

    printf 'MOTIONEYE_KITCHEN__ADMIN_PASSWORD=%s\n' "$(load_secret '.motioneye_kitchen.app.admin_user')"
    printf 'MOTIONEYE_KITCHEN__STREAM_PASSWORD=%s\n' "$(load_secret '.motioneye_kitchen.app.stream_user')"
    printf 'MOTIONEYE_KITCHEN__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.motioneye_kitchen.apache.status_user')"
    printf 'MOTIONEYE_KITCHEN__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.motioneye_kitchen.apache.prometheus_user')"

    printf 'NODEEXPORTER__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_nodeexporter.apache.status_user')"
    printf 'NODEEXPORTER__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_nodeexporter.apache.prometheus_user')"

    printf 'NODEEXPORTER_ODROID_H3__MATEJ_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h3.app.matej_user')"
    printf 'NODEEXPORTER_ODROID_H3__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h3.app.homelab_viewer_user')"
    printf 'NODEEXPORTER_ODROID_H3__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h3.app.homelab_test_user')"
    printf 'NODEEXPORTER_ODROID_H3__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h3.app.prometheus_user')"
    printf 'NODEEXPORTER_ODROID_H3__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h3.apache.status_user')"
    printf 'NODEEXPORTER_ODROID_H3__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h3.apache.prometheus_user')"

    printf 'NODEEXPORTER_ODROID_H4_ULTRA__MATEJ_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.app.matej_user')"
    printf 'NODEEXPORTER_ODROID_H4_ULTRA__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.app.homelab_viewer_user')"
    printf 'NODEEXPORTER_ODROID_H4_ULTRA__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.app.homelab_test_user')"
    printf 'NODEEXPORTER_ODROID_H4_ULTRA__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.app.prometheus_user')"
    printf 'NODEEXPORTER_ODROID_H4_ULTRA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.apache.status_user')"
    printf 'NODEEXPORTER_ODROID_H4_ULTRA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.apache.prometheus_user')"

    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__MATEJ_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.app.matej_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.app.homelab_viewer_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.app.homelab_test_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.app.prometheus_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.apache.status_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.apache.prometheus_user')"

    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__MATEJ_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.app.matej_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.app.homelab_viewer_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.app.homelab_test_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.app.prometheus_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.apache.status_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.apache.prometheus_user')"

    printf 'NPMCACHE__REDIS_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.npmcache.redis.prometheus_user')"
    printf 'NPMCACHE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.npmcache.apache.status_user')"
    printf 'NPMCACHE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.npmcache.apache.prometheus_user')"

    printf 'NTFY__MATEJ_PASSWORD=%s\n' "$(load_secret '.ntfy.app.matej_user')"
    printf 'NTFY__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.ntfy.app.homelab_test_user')"
    printf 'NTFY__HOMELAB_PUBLISHER_PASSWORD=%s\n' "$(load_secret '.ntfy.app.homelab_publisher_user')"
    printf 'NTFY__HOMELAB_PUBLISHER_TOKEN=%s\n' "$(load_secret '.ntfy.app.homelab_publisher_token')"
    printf 'NTFY__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.ntfy.docker_sockguard.prometheus_user')"
    printf 'NTFY__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.ntfy.apache.status_user')"
    printf 'NTFY__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.ntfy.apache.prometheus_user')"

    # TODO: Enable NetAlertX
    # printf 'NETALERTX__ADMIN_PASSWORD=%s\n' "$(load_secret '.netalertx.app.admin_user')"
    # printf 'NETALERTX__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.netalertx.app.prometheus_user')"
    # printf 'NETALERTX__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.ntfy.apache.status_user')"
    # printf 'NETALERTX__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.ntfy.apache.prometheus_user')"

    printf 'OLLAMA__MATEJ_PASSWORD=%s\n' "$(load_secret '.ollama.app.matej_user')"
    printf 'OLLAMA__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.ollama.app.homelab_viewer_user')"
    printf 'OLLAMA__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.ollama.app.homelab_test_user')"
    printf 'OLLAMA__OPENWEBUI_PASSWORD=%s\n' "$(load_secret '.ollama.app.openwebui_user')"
    printf 'OLLAMA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.ollama.apache.status_user')"
    printf 'OLLAMA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.ollama.apache.prometheus_user')"

    printf 'OLLAMA_PRIVATE__MATEJ_PASSWORD=%s\n' "$(load_secret '.ollama_private.app.matej_user')"
    printf 'OLLAMA_PRIVATE__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.ollama_private.app.homelab_viewer_user')"
    printf 'OLLAMA_PRIVATE__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.ollama_private.app.homelab_test_user')"
    printf 'OLLAMA_PRIVATE__OPENWEBUI_PASSWORD=%s\n' "$(load_secret '.ollama_private.app.openwebui_user')"
    printf 'OLLAMA_PRIVATE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.ollama_private.apache.status_user')"
    printf 'OLLAMA_PRIVATE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.ollama_private.apache.prometheus_user')"

    printf 'OMADACONTROLLER__HOMELAB_ADMIN_PASSWORD=%s\n' "$(load_secret '.omadacontroller.app.homelab_admin_user')"
    printf 'OMADACONTROLLER__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.omadacontroller.app.homelab_test_user')"
    printf 'OMADACONTROLLER__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.omadacontroller.app.homelab_viewer_user')"
    printf 'OMADACONTROLLER__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.omadacontroller.apache.status_user')"
    printf 'OMADACONTROLLER__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.omadacontroller.apache.prometheus_user')"

    printf 'OPENWEBUI__MATEJ_PASSWORD=%s\n' "$(load_secret '.openwebui.app.matej_user')"
    printf 'OPENWEBUI__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.openwebui.app.homelab_test_user')"
    printf 'OPENWEBUI__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.openwebui.apache.status_user')"
    printf 'OPENWEBUI__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.openwebui.apache.prometheus_user')"

    printf 'OPENWEBUI_PRIVATE__MATEJ_PASSWORD=%s\n' "$(load_secret '.openwebui_private.app.matej_user')"
    printf 'OPENWEBUI_PRIVATE__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.openwebui_private.app.homelab_test_user')"
    printf 'OPENWEBUI_PRIVATE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.openwebui_private.apache.status_user')"
    printf 'OPENWEBUI_PRIVATE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.openwebui_private.apache.prometheus_user')"

    printf 'OPENSPEEDTEST__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.openspeedtest.apache.status_user')"
    printf 'OPENSPEEDTEST__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.openspeedtest.apache.prometheus_user')"

    printf 'PIHOLE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_pihole.apache.status_user')"
    printf 'PIHOLE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_pihole.apache.prometheus_user')"

    printf 'PIHOLE_1__ADMIN_PASSWORD=%s\n' "$(load_secret '.pihole_1.app.admin_user')"
    printf 'PIHOLE_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_1.app.prometheus_user')"
    printf 'PIHOLE_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.pihole_1.apache.status_user')"
    printf 'PIHOLE_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_1.apache.prometheus_user')"
    printf 'PIHOLE_1__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_1.docker_sockguard.prometheus_user')"

    printf 'PIHOLE_2__ADMIN_PASSWORD=%s\n' "$(load_secret '.pihole_2.app.admin_user')"
    printf 'PIHOLE_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_2.app.prometheus_user')"
    printf 'PIHOLE_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.pihole_2.apache.status_user')"
    printf 'PIHOLE_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_2.apache.prometheus_user')"
    printf 'PIHOLE_2__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_2.docker_sockguard.prometheus_user')"

    printf 'PIHOLE_3__ADMIN_PASSWORD=%s\n' "$(load_secret '.pihole_3.app.admin_user')"
    printf 'PIHOLE_3__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_3.app.prometheus_user')"
    printf 'PIHOLE_3__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.pihole_3.apache.status_user')"
    printf 'PIHOLE_3__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_3.apache.prometheus_user')"
    printf 'PIHOLE_3__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_3.docker_sockguard.prometheus_user')"

    printf 'PIHOLE_4__ADMIN_PASSWORD=%s\n' "$(load_secret '.pihole_4.app.admin_user')"
    printf 'PIHOLE_4__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_4.app.prometheus_user')"
    printf 'PIHOLE_4__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.pihole_4.apache.status_user')"
    printf 'PIHOLE_4__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_4.apache.prometheus_user')"
    printf 'PIHOLE_4__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_4.docker_sockguard.prometheus_user')"

    printf 'PLANKA__MATEJ_PASSWORD=%s\n' "$(load_secret '.planka.app.matej_user')"
    printf 'PLANKA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.planka.apache.status_user')"
    printf 'PLANKA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.planka.apache.prometheus_user')"

    printf 'PREBUDGET__MATEJ_PASSWORD=%s\n' "$(load_secret '.prebudget.app.matej_user')"
    printf 'PREBUDGET__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.prebudget.apache.status_user')"
    printf 'PREBUDGET__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.prebudget.apache.prometheus_user')"

    printf 'PROMETHEUS__MATEJ_PASSWORD=%s\n' "$(load_secret '.prometheus.app.matej_user')"
    printf 'PROMETHEUS__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.prometheus.app.homelab_viewer_user')"
    printf 'PROMETHEUS__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.prometheus.app.homelab_test_user')"
    printf 'PROMETHEUS__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.prometheus.app.prometheus_user')"
    printf 'PROMETHEUS__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.prometheus.apache.status_user')"
    printf 'PROMETHEUS__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.prometheus.apache.prometheus_user')"

    printf 'RENOVATEBOT__RUNWISP_ADMIN_PASSWORD=%s\n' "$(load_secret '.renovatebot.runwisp.admin_user')"
    printf 'RENOVATEBOT__RUNWISP_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.renovatebot.runwisp.prometheus_user')"
    printf 'RENOVATEBOT__RUNWISP_VIEWER_PASSWORD=%s\n' "$(load_secret '.renovatebot.runwisp.viewer_user')"
    printf 'RENOVATEBOT__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.renovatebot.docker_sockguard.prometheus_user')"
    printf 'RENOVATEBOT__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.renovatebot.apache.status_user')"
    printf 'RENOVATEBOT__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.renovatebot.apache.prometheus_user')"

    printf 'REPORTPORTAL__API_KEY=%s\n' "$(load_secret '.reportportal.app.api_key')"
    printf 'REPORTPORTAL__ADMIN_PASSWORD=%s\n' "$(load_secret '.reportportal.app.admin_user')"
    printf 'REPORTPORTAL__MATEJ_PASSWORD=%s\n' "$(load_secret '.reportportal.app.matej_user')"
    printf 'REPORTPORTAL__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.reportportal.app.homelab_test_user')"
    printf 'REPORTPORTAL__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.reportportal.apache.status_user')"
    printf 'REPORTPORTAL__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.reportportal.apache.prometheus_user')"

    printf 'SMOKEPING__MATEJ_PASSWORD=%s\n' "$(load_secret '.smokeping.app.matej_user')"
    printf 'SMOKEPING__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.smokeping.app.homelab_viewer_user')"
    printf 'SMOKEPING__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.smokeping.app.homelab_test_user')"
    printf 'SMOKEPING__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.smokeping.apache.status_user')"
    printf 'SMOKEPING__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.smokeping.apache.prometheus_user')"

    printf 'SMTP4DEV__MATEJ_PASSWORD=%s\n' "$(load_secret '.smtp4dev.app.matej_user')"
    printf 'SMTP4DEV__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.smtp4dev.app.homelab_viewer_user')"
    printf 'SMTP4DEV__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.smtp4dev.app.homelab_test_user')"
    printf 'SMTP4DEV__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.smtp4dev.apache.status_user')"
    printf 'SMTP4DEV__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.smtp4dev.apache.prometheus_user')"

    printf 'SPEEDTESTTRACKER__MATEJ_PASSWORD=%s\n' "$(load_secret '.speedtesttracker.app.matej_user')"
    printf 'SPEEDTESTTRACKER__API_KEY_READONLY=%s\n' "$(load_secret '.speedtesttracker.app.api_key_readonly')"
    printf 'SPEEDTESTTRACKER__API_KEY_WRITEONLY=%s\n' "$(load_secret '.speedtesttracker.app.api_key_writeonly')"
    printf 'SPEEDTESTTRACKER__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.speedtesttracker.apache.status_user')"
    printf 'SPEEDTESTTRACKER__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.speedtesttracker.apache.prometheus_user')"

    printf 'TVHEADEND__MATEJ_PASSWORD=%s\n' "$(load_secret '.tvheadend.app.matej_user')"
    printf 'TVHEADEND__STREAM_PASSWORD=%s\n' "$(load_secret '.tvheadend.app.stream_user')"
    printf 'TVHEADEND__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.tvheadend.app.homelab_test_user')"
    printf 'TVHEADEND__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.tvheadend.app.homelab_viewer_user')"
    printf 'TVHEADEND__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.tvheadend.apache.status_user')"
    printf 'TVHEADEND__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.tvheadend.apache.prometheus_user')"

    printf 'UNBOUND__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_unbound.apache.status_user')"
    printf 'UNBOUND__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_unbound.apache.prometheus_user')"

    printf 'UNBOUND_DEFAULT_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_default_1.app.matej_user')"
    printf 'UNBOUND_DEFAULT_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_default_1.app.homelab_viewer_user')"
    printf 'UNBOUND_DEFAULT_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_default_1.app.homelab_test_user')"
    printf 'UNBOUND_DEFAULT_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_default_1.app.prometheus_user')"
    printf 'UNBOUND_DEFAULT_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_default_1.apache.status_user')"
    printf 'UNBOUND_DEFAULT_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_default_1.apache.prometheus_user')"

    printf 'UNBOUND_GUESTS_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_guests_1.app.matej_user')"
    printf 'UNBOUND_GUESTS_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_guests_1.app.homelab_viewer_user')"
    printf 'UNBOUND_GUESTS_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_guests_1.app.homelab_test_user')"
    printf 'UNBOUND_GUESTS_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_guests_1.app.prometheus_user')"
    printf 'UNBOUND_GUESTS_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_guests_1.apache.status_user')"
    printf 'UNBOUND_GUESTS_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_guests_1.apache.prometheus_user')"

    printf 'UNBOUND_IOT_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_iot_1.app.matej_user')"
    printf 'UNBOUND_IOT_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_iot_1.app.homelab_viewer_user')"
    printf 'UNBOUND_IOT_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_iot_1.app.homelab_test_user')"
    printf 'UNBOUND_IOT_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_iot_1.app.prometheus_user')"
    printf 'UNBOUND_IOT_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_iot_1.apache.status_user')"
    printf 'UNBOUND_IOT_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_iot_1.apache.prometheus_user')"

    printf 'UNBOUND_MATEJ_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_matej_1.app.matej_user')"
    printf 'UNBOUND_MATEJ_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_matej_1.app.homelab_viewer_user')"
    printf 'UNBOUND_MATEJ_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_matej_1.app.homelab_test_user')"
    printf 'UNBOUND_MATEJ_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_matej_1.app.prometheus_user')"
    printf 'UNBOUND_MATEJ_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_matej_1.apache.status_user')"
    printf 'UNBOUND_MATEJ_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_matej_1.apache.prometheus_user')"

    printf 'UNBOUND_MONIKA_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_monika_1.app.matej_user')"
    printf 'UNBOUND_MONIKA_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_monika_1.app.homelab_viewer_user')"
    printf 'UNBOUND_MONIKA_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_monika_1.app.homelab_test_user')"
    printf 'UNBOUND_MONIKA_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_monika_1.app.prometheus_user')"
    printf 'UNBOUND_MONIKA_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_monika_1.apache.status_user')"
    printf 'UNBOUND_MONIKA_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_monika_1.apache.prometheus_user')"

    printf 'UNBOUND_INTERNAL_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_internal_1.app.matej_user')"
    printf 'UNBOUND_INTERNAL_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_internal_1.app.homelab_viewer_user')"
    printf 'UNBOUND_INTERNAL_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_internal_1.app.homelab_test_user')"
    printf 'UNBOUND_INTERNAL_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_internal_1.app.prometheus_user')"
    printf 'UNBOUND_INTERNAL_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_internal_1.apache.status_user')"
    printf 'UNBOUND_INTERNAL_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_internal_1.apache.prometheus_user')"

    printf 'UNBOUND_BLACKHOLE_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_1.app.matej_user')"
    printf 'UNBOUND_BLACKHOLE_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_1.app.homelab_viewer_user')"
    printf 'UNBOUND_BLACKHOLE_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_1.app.homelab_test_user')"
    printf 'UNBOUND_BLACKHOLE_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_1.app.prometheus_user')"
    printf 'UNBOUND_BLACKHOLE_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_1.apache.status_user')"
    printf 'UNBOUND_BLACKHOLE_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_1.apache.prometheus_user')"

    printf 'UNBOUND_DEFAULT_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_default_2.app.matej_user')"
    printf 'UNBOUND_DEFAULT_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_default_2.app.homelab_viewer_user')"
    printf 'UNBOUND_DEFAULT_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_default_2.app.homelab_test_user')"
    printf 'UNBOUND_DEFAULT_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_default_2.app.prometheus_user')"
    printf 'UNBOUND_DEFAULT_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_default_2.apache.status_user')"
    printf 'UNBOUND_DEFAULT_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_default_2.apache.prometheus_user')"

    printf 'UNBOUND_GUESTS_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_guests_2.app.matej_user')"
    printf 'UNBOUND_GUESTS_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_guests_2.app.homelab_viewer_user')"
    printf 'UNBOUND_GUESTS_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_guests_2.app.homelab_test_user')"
    printf 'UNBOUND_GUESTS_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_guests_2.app.prometheus_user')"
    printf 'UNBOUND_GUESTS_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_guests_2.apache.status_user')"
    printf 'UNBOUND_GUESTS_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_guests_2.apache.prometheus_user')"

    printf 'UNBOUND_IOT_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_iot_2.app.matej_user')"
    printf 'UNBOUND_IOT_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_iot_2.app.homelab_viewer_user')"
    printf 'UNBOUND_IOT_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_iot_2.app.homelab_test_user')"
    printf 'UNBOUND_IOT_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_iot_2.app.prometheus_user')"
    printf 'UNBOUND_IOT_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_iot_2.apache.status_user')"
    printf 'UNBOUND_IOT_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_iot_2.apache.prometheus_user')"

    printf 'UNBOUND_MATEJ_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_matej_2.app.matej_user')"
    printf 'UNBOUND_MATEJ_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_matej_2.app.homelab_viewer_user')"
    printf 'UNBOUND_MATEJ_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_matej_2.app.homelab_test_user')"
    printf 'UNBOUND_MATEJ_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_matej_2.app.prometheus_user')"
    printf 'UNBOUND_MATEJ_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_matej_2.apache.status_user')"
    printf 'UNBOUND_MATEJ_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_matej_2.apache.prometheus_user')"

    printf 'UNBOUND_MONIKA_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_monika_2.app.matej_user')"
    printf 'UNBOUND_MONIKA_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_monika_2.app.homelab_viewer_user')"
    printf 'UNBOUND_MONIKA_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_monika_2.app.homelab_test_user')"
    printf 'UNBOUND_MONIKA_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_monika_2.app.prometheus_user')"
    printf 'UNBOUND_MONIKA_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_monika_2.apache.status_user')"
    printf 'UNBOUND_MONIKA_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_monika_2.apache.prometheus_user')"

    printf 'UNBOUND_INTERNAL_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_internal_2.app.matej_user')"
    printf 'UNBOUND_INTERNAL_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_internal_2.app.homelab_viewer_user')"
    printf 'UNBOUND_INTERNAL_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_internal_2.app.homelab_test_user')"
    printf 'UNBOUND_INTERNAL_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_internal_2.app.prometheus_user')"
    printf 'UNBOUND_INTERNAL_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_internal_2.apache.status_user')"
    printf 'UNBOUND_INTERNAL_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_internal_2.apache.prometheus_user')"

    printf 'UNBOUND_BLACKHOLE_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_2.app.matej_user')"
    printf 'UNBOUND_BLACKHOLE_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_2.app.homelab_viewer_user')"
    printf 'UNBOUND_BLACKHOLE_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_2.app.homelab_test_user')"
    printf 'UNBOUND_BLACKHOLE_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_2.app.prometheus_user')"
    printf 'UNBOUND_BLACKHOLE_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_2.apache.status_user')"
    printf 'UNBOUND_BLACKHOLE_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_2.apache.prometheus_user')"

    printf 'UNIFICONTROLLER__HOMELAB_ADMIN_PASSWORD=%s\n' "$(load_secret '.unificontroller.app.homelab_admin_user')"
    printf 'UNIFICONTROLLER__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unificontroller.app.homelab_viewer_user')"
    printf 'UNIFICONTROLLER__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unificontroller.app.homelab_test_user')"
    printf 'UNIFICONTROLLER__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unificontroller.apache.status_user')"
    printf 'UNIFICONTROLLER__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unificontroller.apache.prometheus_user')"

    printf 'UPTIMEKUMA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_uptimekuma.apache.status_user')"
    printf 'UPTIMEKUMA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_uptimekuma.apache.prometheus_user')"

    printf 'UPTIMEKUMA_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.uptimekuma_1.app.matej_user')"
    printf 'UPTIMEKUMA_1__API_KEY=%s\n' "$(load_secret '.uptimekuma_1.app.api_key')"
    printf 'UPTIMEKUMA_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.uptimekuma_1.apache.status_user')"
    printf 'UPTIMEKUMA_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.uptimekuma_1.apache.prometheus_user')"

    printf 'UPTIMEKUMA_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.uptimekuma_2.app.matej_user')"
    printf 'UPTIMEKUMA_2__API_KEY=%s\n' "$(load_secret '.uptimekuma_2.app.api_key')"
    printf 'UPTIMEKUMA_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.uptimekuma_2.apache.status_user')"
    printf 'UPTIMEKUMA_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.uptimekuma_2.apache.prometheus_user')"

    printf 'VAULTWARDEN__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.vaultwarden.app.homelab_test_user')"
    printf 'VAULTWARDEN__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.vaultwarden.apache.status_user')"
    printf 'VAULTWARDEN__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.vaultwarden.apache.prometheus_user')"

    printf 'VIKUNJA__MATEJ_PASSWORD=%s\n' "$(load_secret '.vikunja.app.matej_user')"
    printf 'VIKUNJA__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.vikunja.app.homelab_test_user')"
    printf 'VIKUNJA__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.vikunja.app.prometheus_user')"
    printf 'VIKUNJA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.vikunja.apache.status_user')"
    printf 'VIKUNJA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.vikunja.apache.prometheus_user')"

    printf 'VNC__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_vnc.apache.status_user')"
    printf 'VNC__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_vnc.apache.prometheus_user')"

    printf 'VNC_RASPBERRY_PI_4B_4G__NOVNC_MATEJ_PASSWORD=%s\n' "$(load_secret '.vnc_raspberry_pi_4b_4g.novnc.matej_user')"
    printf 'VNC_RASPBERRY_PI_4B_4G__WAYVNC_HOMELAB_PASSWORD=%s\n' "$(load_secret '.vnc_raspberry_pi_4b_4g.wayvnc.homelab_user')"
    printf 'VNC_RASPBERRY_PI_4B_4G__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.vnc_raspberry_pi_4b_4g.apache.status_user')"
    printf 'VNC_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.vnc_raspberry_pi_4b_4g.apache.prometheus_user')"

    printf 'WIKIPEDIA__MATEJ_PASSWORD=%s\n' "$(load_secret '.kiwix_wikipedia.app.matej_user')"
    printf 'WIKIPEDIA__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.kiwix_wikipedia.app.homelab_viewer_user')"
    printf 'WIKIPEDIA__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.kiwix_wikipedia.app.homelab_test_user')"
    printf 'WIKIPEDIA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.kiwix_wikipedia.apache.status_user')"
    printf 'WIKIPEDIA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.kiwix_wikipedia.apache.prometheus_user')"

    printf 'WIKTIONARY__MATEJ_PASSWORD=%s\n' "$(load_secret '.kiwix_wiktionary.app.matej_user')"
    printf 'WIKTIONARY__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.kiwix_wiktionary.app.homelab_viewer_user')"
    printf 'WIKTIONARY__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.kiwix_wiktionary.app.homelab_test_user')"
    printf 'WIKTIONARY__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.kiwix_wiktionary.apache.status_user')"
    printf 'WIKTIONARY__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.kiwix_wiktionary.apache.prometheus_user')"
} >>'.secrets.env'

chmod 0400 '.secrets.env'
