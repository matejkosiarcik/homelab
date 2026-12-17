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
    printf 'ACTUALBUDGET__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.actualbudget.proxy.status_user')"
    printf 'ACTUALBUDGET__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.actualbudget.metrics.prometheus_user')"

    printf 'ADVENTURELOG__MONIKA_PASSWORD=%s\n' "$(load_secret '.adventurelog.app.monika_user')"
    printf 'ADVENTURELOG__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.adventurelog.app.homelab_test_user')"
    printf 'ADVENTURELOG__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.adventurelog.proxy.status_user')"
    printf 'ADVENTURELOG__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.adventurelog.metrics.prometheus_user')"
    printf 'ADVENTURELOG_BACKEND__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.adventurelog.proxy.status_user')"
    printf 'ADVENTURELOG_BACKEND__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.adventurelog.metrics.prometheus_user')"

    printf 'BENTOPDF__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.bentopdf.proxy.status_user')"
    printf 'BENTOPDF__MATEJ_PASSWORD=%s\n' "$(load_secret '.bentopdf.app.matej_user')"
    printf 'BENTOPDF__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.bentopdf.app.homelab_viewer_user')"
    printf 'BENTOPDF__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.bentopdf.metrics.prometheus_user')"

    printf 'TAILSCALE__MATEJ_PASSWORD=%s\n' "$(load_secret '.tailscale.app.matej_user')"
    printf 'TAILSCALE__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.tailscale.app.homelab_viewer_user')"
    printf 'TAILSCALE__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.tailscale.app.homelab_test_user')"
    printf 'TAILSCALE__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.tailscale.metrics.prometheus_user')"
    printf 'TAILSCALE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.tailscale.proxy.status_user')"
    printf 'TAILSCALE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.tailscale.metrics.prometheus_user')"

    printf 'CERTBOT__MATEJ_PASSWORD=%s\n' "$(load_secret '.certbot.app.matej_user')"
    printf 'CERTBOT__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.certbot.app.homelab_viewer_user')"
    printf 'CERTBOT__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.certbot.app.homelab_test_user')"
    printf 'CERTBOT__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.certbot.proxy.status_user')"
    printf 'CERTBOT__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.certbot.metrics.prometheus_user')"

    printf 'CHANGEDETECTION__ADMIN_PASSWORD=%s\n' "$(load_secret '.changedetection.app.admin_user')"
    printf 'CHANGEDETECTION__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.changedetection.proxy.status_user')"
    printf 'CHANGEDETECTION__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.changedetection.metrics.prometheus_user')"

    printf 'DATA__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.samba_data.metrics.prometheus_user')"
    printf 'DATA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.samba_data.proxy.status_user')"
    printf 'DATA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.samba_data.metrics.prometheus_user')"

    printf 'DAWARICH__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.dawarich.app.homelab_test_user')"
    printf 'DAWARICH__MATEJ_API_KEY=%s\n' "$(load_secret '.dawarich.app.matej_api_key')"
    printf 'DAWARICH__MATEJ_PASSWORD=%s\n' "$(load_secret '.dawarich.app.matej_user')"
    printf 'DAWARICH__REDIS_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dawarich.metrics.prometheus_user')"
    printf 'DAWARICH__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dawarich.proxy.status_user')"
    printf 'DAWARICH__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dawarich.metrics.prometheus_user')"
    printf 'DAWARICH__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dawarich.metrics.prometheus_user')"

    printf 'DOCKERCACHE_DOCKERHUB__MATEJ_PASSWORD=%s\n' "$(load_secret '.dockercache_dockerhub.app.matej_user')"
    printf 'DOCKERCACHE_DOCKERHUB__REDIS_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockercache_dockerhub.metrics.prometheus_user')"
    printf 'DOCKERCACHE_DOCKERHUB__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dockercache_dockerhub.proxy.status_user')"
    printf 'DOCKERCACHE_DOCKERHUB__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockercache_dockerhub.metrics.prometheus_user')"

    printf 'DOCKERSTATS__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_dockerstats.proxy.status_user')"
    printf 'DOCKERSTATS__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_dockerstats.metrics.prometheus_user')"

    printf 'DOCKERSTATS_ODROID_H3__MATEJ_PASSWORD=%s\n' "$(load_secret .'dockerstats_odroid_h3.app.matej_user')"
    printf 'DOCKERSTATS_ODROID_H3__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret .'dockerstats_odroid_h3.app.homelab_viewer_user')"
    printf 'DOCKERSTATS_ODROID_H3__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret .'dockerstats_odroid_h3.app.homelab_test_user')"
    printf 'DOCKERSTATS_ODROID_H3__PROMETHEUS_PASSWORD=%s\n' "$(load_secret .'dockerstats_odroid_h3.metrics.prometheus_user')"
    printf 'DOCKERSTATS_ODROID_H3__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h3.metrics.prometheus_user')"
    printf 'DOCKERSTATS_ODROID_H3__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret .'dockerstats_odroid_h3.proxy.status_user')"
    printf 'DOCKERSTATS_ODROID_H3__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret .'dockerstats_odroid_h3.metrics.prometheus_user')"

    printf 'DOCKERSTATS_ODROID_H4_ULTRA__MATEJ_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h4_ultra.app.matej_user')"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h4_ultra.app.homelab_viewer_user')"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h4_ultra.app.homelab_test_user')"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h4_ultra.metrics.prometheus_user')"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h4_ultra.metrics.prometheus_user')"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h4_ultra.proxy.status_user')"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_odroid_h4_ultra.metrics.prometheus_user')"

    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__MATEJ_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.app.matej_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.app.homelab_viewer_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.app.homelab_test_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.metrics.prometheus_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.metrics.prometheus_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.proxy.status_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.metrics.prometheus_user')"

    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__MATEJ_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.app.matej_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.app.homelab_viewer_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.app.homelab_test_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.metrics.prometheus_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.metrics.prometheus_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.proxy.status_user')"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.metrics.prometheus_user')"

    printf 'DOZZLEAGENT__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_dozzleagent.proxy.status_user')"
    printf 'DOZZLEAGENT__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_dozzleagent.metrics.prometheus_user')"

    printf 'DOZZLEAGENT_ODROID_H3__MATEJ_PASSWORD=%s\n' "$(load_secret '.dozzleagent_odroid_h3.app.matej_user')"
    printf 'DOZZLEAGENT_ODROID_H3__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_odroid_h3.metrics.prometheus_user')"
    printf 'DOZZLEAGENT_ODROID_H3__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_odroid_h3.proxy.status_user')"
    printf 'DOZZLEAGENT_ODROID_H3__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_odroid_h3.metrics.prometheus_user')"

    printf 'DOZZLEAGENT_ODROID_H4_ULTRA__MATEJ_PASSWORD=%s\n' "$(load_secret '.dozzleagent_odroid_h4_ultra.app.matej_user')"
    printf 'DOZZLEAGENT_ODROID_H4_ULTRA__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_odroid_h4_ultra.metrics.prometheus_user')"
    printf 'DOZZLEAGENT_ODROID_H4_ULTRA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_odroid_h4_ultra.proxy.status_user')"
    printf 'DOZZLEAGENT_ODROID_H4_ULTRA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_odroid_h4_ultra.metrics.prometheus_user')"

    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_2G__MATEJ_PASSWORD=%s\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_2g.app.matej_user')"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_2G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_2g.metrics.prometheus_user')"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_2G__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_2g.proxy.status_user')"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_2G__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_2g.metrics.prometheus_user')"

    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_4G__MATEJ_PASSWORD=%s\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_4g.app.matej_user')"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_4G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_4g.metrics.prometheus_user')"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_4G__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_4g.proxy.status_user')"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_4g.metrics.prometheus_user')"

    printf 'DONETICK__MATEJ_PASSWORD=%s\n' "$(load_secret '.donetick.app.matej_user')"
    printf 'DONETICK__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.donetick.proxy.status_user')"
    printf 'DONETICK__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.donetick.metrics.prometheus_user')"

    printf 'DOZZLE__MATEJ_PASSWORD=%s\n' "$(load_secret '.dozzle.app.matej_user')"
    printf 'DOZZLE__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.dozzle.app.homelab_test_user')"
    printf 'DOZZLE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.dozzle.proxy.status_user')"
    printf 'DOZZLE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.dozzle.metrics.prometheus_user')"

    printf 'GATUS__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_gatus.proxy.status_user')"
    printf 'GATUS__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_gatus.metrics.prometheus_user')"

    printf 'GATUS_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.gatus_1.app.matej_user')"
    printf 'GATUS_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.gatus_1.app.homelab_viewer_user')"
    printf 'GATUS_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.gatus_1.app.homelab_test_user')"
    printf 'GATUS_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.gatus_1.metrics.prometheus_user')"
    printf 'GATUS_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.gatus_1.proxy.status_user')"
    printf 'GATUS_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.gatus_1.metrics.prometheus_user')"

    printf 'GATUS_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.gatus_2.app.matej_user')"
    printf 'GATUS_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.gatus_2.app.homelab_viewer_user')"
    printf 'GATUS_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.gatus_2.app.homelab_test_user')"
    printf 'GATUS_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.gatus_2.metrics.prometheus_user')"
    printf 'GATUS_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.gatus_2.proxy.status_user')"
    printf 'GATUS_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.gatus_2.metrics.prometheus_user')"

    printf 'GITCACHE_GITHUB__MATEJ_PASSWORD=%s\n' "$(load_secret '.gitcache_github.app.matej_user')"
    printf 'GITCACHE_GITHUB__REDIS_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.gitcache_github.metrics.prometheus_user')"
    printf 'GITCACHE_GITHUB__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.gitcache_github.proxy.status_user')"
    printf 'GITCACHE_GITHUB__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.gitcache_github.metrics.prometheus_user')"

    printf 'GOTIFY__MATEJ_PASSWORD=%s\n' "$(load_secret '.gotify.app.matej_user')"
    printf 'GOTIFY__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.gotify.app.homelab_test_user')"
    printf 'GOTIFY__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.gotify.proxy.status_user')"
    printf 'GOTIFY__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.gotify.app.homelab_viewer_user')"
    printf 'GOTIFY__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.gotify.metrics.prometheus_user')"

    printf 'GRAFANA__MATEJ_PASSWORD=%s\n' "$(load_secret '.grafana.app.matej_user')"
    printf 'GRAFANA__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.grafana.app.homelab_viewer_user')"
    printf 'GRAFANA__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.grafana.app.homelab_test_user')"
    printf 'GRAFANA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.grafana.proxy.status_user')"
    printf 'GRAFANA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.grafana.metrics.prometheus_user')"

    printf 'HEALTHCHECKS__MATEJ_PASSWORD=%s\n' "$(load_secret '.healthchecks.app.matej_user')"
    printf 'HEALTHCHECKS__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.healthchecks.app.homelab_test_user')"
    printf 'HEALTHCHECKS__API_KEY_READONLY=%s\n' "$(load_secret '.healthchecks.app.api_key_readonly')"
    printf 'HEALTHCHECKS__API_KEY_READWRITE=%s\n' "$(load_secret '.healthchecks.app.api_key_readwrite')"
    printf 'HEALTHCHECKS__PING_KEY=%s\n' "$(load_secret '.healthchecks.app.ping_key')"
    printf 'HEALTHCHECKS__PROMETHEUS_PROJECT=%s\n' "$(load_secret '.healthchecks.app.project_id')"
    printf 'HEALTHCHECKS__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.healthchecks.proxy.status_user')"
    printf 'HEALTHCHECKS__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.healthchecks.metrics.prometheus_user')"

    printf 'HOMEASSISTANT__MATEJ_PASSWORD=%s\n' "$(load_secret '.homeassistant.app.matej_user')"
    printf 'HOMEASSISTANT__HOMELAB_ADMIN_PASSWORD=%s\n' "$(load_secret '.homeassistant.app.homelab_admin_user')"
    printf 'HOMEASSISTANT__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.homeassistant.app.homelab_viewer_user')"
    printf 'HOMEASSISTANT__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.homeassistant.app.homelab_test_user')"
    printf 'HOMEASSISTANT__PROMETHEUS_BEARER_TOKEN=%s\n' "$(load_secret '.homeassistant.app.homelab_viewer_api_key')"
    printf 'HOMEASSISTANT__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.homeassistant.proxy.status_user')"
    printf 'HOMEASSISTANT__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.homeassistant.metrics.prometheus_user')"

    printf 'HOMEPAGE__ADMIN_PASSWORD=%s\n' "$(load_secret '.homepage.app.admin_user')"
    printf 'HOMEPAGE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.homepage.proxy.status_user')"
    printf 'HOMEPAGE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.homepage.metrics.prometheus_user')"

    printf 'JELLYFIN__MATEJ_PASSWORD=%s\n' "$(load_secret '.jellyfin.app.matej_user')"
    printf 'JELLYFIN__MONIKA_PASSWORD=%s\n' "$(load_secret '.jellyfin.app.monika_user')"
    printf 'JELLYFIN__HOMELAB_ADMIN_PASSWORD=%s\n' "$(load_secret '.jellyfin.app.homelab_admin_user')"
    printf 'JELLYFIN__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.jellyfin.app.homelab_test_user')"
    printf 'JELLYFIN__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.jellyfin.metrics.prometheus_user')"
    printf 'JELLYFIN__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.jellyfin.proxy.status_user')"
    printf 'JELLYFIN__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.jellyfin.app.homelab_viewer_user')"
    printf 'JELLYFIN__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.jellyfin.metrics.prometheus_user')"

    printf 'KIWIX__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_kiwix.proxy.status_user')"
    printf 'KIWIX__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_kiwix.metrics.prometheus_user')"

    printf 'KOFFAN__APP_PASSWORD=%s\n' "$(load_secret '.koffan.app.admin_user')"
    printf 'KOFFAN__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.koffan.proxy.status_user')"
    printf 'KOFFAN__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.koffan.metrics.prometheus_user')"

    printf 'LIBRETRANSLATE__MATEJ_PASSWORD=%s\n' "$(load_secret '.libretranslate.app.matej_user')"
    printf 'LIBRETRANSLATE__MONIKA_PASSWORD=%s\n' "$(load_secret '.libretranslate.app.monika_user')"
    printf 'LIBRETRANSLATE__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.libretranslate.app.homelab_viewer_user')"
    printf 'LIBRETRANSLATE__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.libretranslate.app.homelab_test_user')"
    printf 'LIBRETRANSLATE__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.libretranslate.metrics.prometheus_user')"
    printf 'LIBRETRANSLATE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.libretranslate.proxy.status_user')"
    printf 'LIBRETRANSLATE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.libretranslate.metrics.prometheus_user')"

    printf 'MINIO__MATEJ_PASSWORD=%s\n' "$(load_secret '.minio.app.matej_user')"
    printf 'MINIO__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.minio.app.homelab_viewer_user')"
    printf 'MINIO__HOMELAB_WRITER_PASSWORD=%s\n' "$(load_secret '.minio.app.homelab_writer_user')"
    printf 'MINIO__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.minio.app.homelab_test_user')"
    printf 'MINIO__PROMETHEUS_BEARER_TOKEN=%s\n' "$(load_secret '.minio.app.prometheus_token')"
    printf 'MINIO__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.minio.proxy.status_user')"
    printf 'MINIO__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.minio.metrics.prometheus_user')"
    printf 'MINIO_CONSOLE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.minio.proxy.status_user')"
    printf 'MINIO_CONSOLE__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.minio.app.homelab_viewer_user')"
    printf 'MINIO_CONSOLE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.minio.metrics.prometheus_user')"

    printf 'MOTIONEYE_KITCHEN__ADMIN_PASSWORD=%s\n' "$(load_secret '.motioneye_kitchen.app.admin_user')"
    printf 'MOTIONEYE_KITCHEN__STREAM_PASSWORD=%s\n' "$(load_secret '.motioneye_kitchen.app.stream_user')"
    printf 'MOTIONEYE_KITCHEN__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.motioneye_kitchen.proxy.status_user')"
    printf 'MOTIONEYE_KITCHEN__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.motioneye_kitchen.metrics.prometheus_user')"

    printf 'NODEEXPORTER__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_nodeexporter.proxy.status_user')"
    printf 'NODEEXPORTER__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_nodeexporter.metrics.prometheus_user')"

    printf 'NODEEXPORTER_ODROID_H3__MATEJ_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h3.app.matej_user')"
    printf 'NODEEXPORTER_ODROID_H3__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h3.app.homelab_viewer_user')"
    printf 'NODEEXPORTER_ODROID_H3__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h3.app.homelab_test_user')"
    printf 'NODEEXPORTER_ODROID_H3__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h3.metrics.prometheus_user')"
    printf 'NODEEXPORTER_ODROID_H3__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h3.proxy.status_user')"
    printf 'NODEEXPORTER_ODROID_H3__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h3.metrics.prometheus_user')"

    printf 'NODEEXPORTER_ODROID_H4_ULTRA__MATEJ_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.app.matej_user')"
    printf 'NODEEXPORTER_ODROID_H4_ULTRA__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.app.homelab_viewer_user')"
    printf 'NODEEXPORTER_ODROID_H4_ULTRA__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.app.homelab_test_user')"
    printf 'NODEEXPORTER_ODROID_H4_ULTRA__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.metrics.prometheus_user')"
    printf 'NODEEXPORTER_ODROID_H4_ULTRA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.proxy.status_user')"
    printf 'NODEEXPORTER_ODROID_H4_ULTRA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.metrics.prometheus_user')"

    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__MATEJ_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.app.matej_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.app.homelab_viewer_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.app.homelab_test_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.metrics.prometheus_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.proxy.status_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.metrics.prometheus_user')"

    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__MATEJ_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.app.matej_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.app.homelab_viewer_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.app.homelab_test_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.metrics.prometheus_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.proxy.status_user')"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.metrics.prometheus_user')"

    printf 'NPMCACHE__MATEJ_PASSWORD=%s\n' "$(load_secret '.npmcache.app.matej_user')"
    printf 'NPMCACHE__REDIS_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.npmcache.metrics.prometheus_user')"
    printf 'NPMCACHE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.npmcache.proxy.status_user')"
    printf 'NPMCACHE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.npmcache.metrics.prometheus_user')"

    printf 'NTFY__MATEJ_PASSWORD=%s\n' "$(load_secret '.ntfy.app.matej_user')"
    printf 'NTFY__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.ntfy.app.homelab_test_user')"
    printf 'NTFY__HOMELAB_PUBLISHER_PASSWORD=%s\n' "$(load_secret '.ntfy.app.homelab_publisher_user')"
    printf 'NTFY__HOMELAB_PUBLISHER_TOKEN=%s\n' "$(load_secret '.ntfy.app.homelab_publisher_token')"
    printf 'NTFY__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.ntfy.metrics.prometheus_user')"
    printf 'NTFY__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.ntfy.proxy.status_user')"
    printf 'NTFY__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.ntfy.app.homelab_viewer_user')"
    printf 'NTFY__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.ntfy.metrics.prometheus_user')"

    # TODO: Enable NetAlertX
    # printf 'NETALERTX__ADMIN_PASSWORD=%s\n' "$(load_secret '.netalertx.app.admin_user')"
    # printf 'NETALERTX__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.netalertx.metrics.prometheus_user')"
    # printf 'NETALERTX__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.ntfy.proxy.status_user')"
    # printf 'NETALERTX__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.ntfy.metrics.prometheus_user')"

    printf 'OLLAMA__MATEJ_PASSWORD=%s\n' "$(load_secret '.ollama.app.matej_user')"
    printf 'OLLAMA__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.ollama.app.homelab_viewer_user')"
    printf 'OLLAMA__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.ollama.app.homelab_test_user')"
    printf 'OLLAMA__OPENWEBUI_PASSWORD=%s\n' "$(load_secret '.ollama.app.openwebui_user')"
    printf 'OLLAMA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.ollama.proxy.status_user')"
    printf 'OLLAMA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.ollama.metrics.prometheus_user')"

    printf 'OLLAMA_PRIVATE__MATEJ_PASSWORD=%s\n' "$(load_secret '.ollama_private.app.matej_user')"
    printf 'OLLAMA_PRIVATE__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.ollama_private.app.homelab_viewer_user')"
    printf 'OLLAMA_PRIVATE__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.ollama_private.app.homelab_test_user')"
    printf 'OLLAMA_PRIVATE__OPENWEBUI_PASSWORD=%s\n' "$(load_secret '.ollama_private.app.openwebui_user')"
    printf 'OLLAMA_PRIVATE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.ollama_private.proxy.status_user')"
    printf 'OLLAMA_PRIVATE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.ollama_private.metrics.prometheus_user')"

    printf 'OMADACONTROLLER__HOMELAB_ADMIN_PASSWORD=%s\n' "$(load_secret '.omadacontroller.app.homelab_admin_user')"
    printf 'OMADACONTROLLER__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.omadacontroller.app.homelab_test_user')"
    printf 'OMADACONTROLLER__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.omadacontroller.app.homelab_viewer_user')"
    printf 'OMADACONTROLLER__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.omadacontroller.proxy.status_user')"
    printf 'OMADACONTROLLER__MATEJ_PASSWORD=%s\n' "$(load_secret '.omadacontroller.app.matej_user')"
    printf 'OMADACONTROLLER__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.omadacontroller.metrics.prometheus_user')"

    printf 'OPENWEBUI__MATEJ_PASSWORD=%s\n' "$(load_secret '.openwebui.app.matej_user')"
    printf 'OPENWEBUI__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.openwebui.app.homelab_test_user')"
    printf 'OPENWEBUI__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.openwebui.proxy.status_user')"
    printf 'OPENWEBUI__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.openwebui.metrics.prometheus_user')"

    printf 'OPENWEBUI_PRIVATE__MATEJ_PASSWORD=%s\n' "$(load_secret '.openwebui_private.app.matej_user')"
    printf 'OPENWEBUI_PRIVATE__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.openwebui_private.app.homelab_test_user')"
    printf 'OPENWEBUI_PRIVATE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.openwebui_private.proxy.status_user')"
    printf 'OPENWEBUI_PRIVATE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.openwebui_private.metrics.prometheus_user')"

    printf 'OPENSPEEDTEST__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.openspeedtest.proxy.status_user')"
    printf 'OPENSPEEDTEST__MATEJ_PASSWORD=%s\n' "$(load_secret '.openspeedtest.app.matej_user')"
    printf 'OPENSPEEDTEST__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.openspeedtest.metrics.prometheus_user')"

    printf 'PIHOLE__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_pihole.proxy.status_user')"
    printf 'PIHOLE__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_pihole.metrics.prometheus_user')"

    printf 'PIHOLE_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.pihole_1.app.admin_user')"
    printf 'PIHOLE_1__ADMIN_PASSWORD=%s\n' "$(load_secret '.pihole_1.app.admin_user')"
    printf 'PIHOLE_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_1.metrics.prometheus_user')"
    printf 'PIHOLE_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.pihole_1.proxy.status_user')"
    printf 'PIHOLE_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_1.metrics.prometheus_user')"
    printf 'PIHOLE_1__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_1.metrics.prometheus_user')"

    printf 'PIHOLE_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.pihole_2.app.admin_user')"
    printf 'PIHOLE_2__ADMIN_PASSWORD=%s\n' "$(load_secret '.pihole_2.app.admin_user')"
    printf 'PIHOLE_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_2.metrics.prometheus_user')"
    printf 'PIHOLE_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.pihole_2.proxy.status_user')"
    printf 'PIHOLE_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_2.metrics.prometheus_user')"
    printf 'PIHOLE_2__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_2.metrics.prometheus_user')"

    printf 'PIHOLE_3__MATEJ_PASSWORD=%s\n' "$(load_secret '.pihole_3.app.admin_user')"
    printf 'PIHOLE_3__ADMIN_PASSWORD=%s\n' "$(load_secret '.pihole_3.app.admin_user')"
    printf 'PIHOLE_3__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_3.metrics.prometheus_user')"
    printf 'PIHOLE_3__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.pihole_3.proxy.status_user')"
    printf 'PIHOLE_3__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_3.metrics.prometheus_user')"
    printf 'PIHOLE_3__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_3.metrics.prometheus_user')"

    printf 'PIHOLE_4__MATEJ_PASSWORD=%s\n' "$(load_secret '.pihole_4.app.admin_user')"
    printf 'PIHOLE_4__ADMIN_PASSWORD=%s\n' "$(load_secret '.pihole_4.app.admin_user')"
    printf 'PIHOLE_4__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_4.metrics.prometheus_user')"
    printf 'PIHOLE_4__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.pihole_4.proxy.status_user')"
    printf 'PIHOLE_4__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_4.metrics.prometheus_user')"
    printf 'PIHOLE_4__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.pihole_4.metrics.prometheus_user')"

    printf 'PLANKA__MATEJ_PASSWORD=%s\n' "$(load_secret '.planka.app.matej_user')"
    printf 'PLANKA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.planka.proxy.status_user')"
    printf 'PLANKA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.planka.metrics.prometheus_user')"

    printf 'PREBUDGET__MATEJ_PASSWORD=%s\n' "$(load_secret '.prebudget.app.matej_user')"
    printf 'PREBUDGET__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.prebudget.proxy.status_user')"
    printf 'PREBUDGET__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.prebudget.metrics.prometheus_user')"

    printf 'PROMETHEUS__MATEJ_PASSWORD=%s\n' "$(load_secret '.prometheus.app.matej_user')"
    printf 'PROMETHEUS__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.prometheus.app.homelab_viewer_user')"
    printf 'PROMETHEUS__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.prometheus.app.homelab_test_user')"
    printf 'PROMETHEUS__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.prometheus.metrics.prometheus_user')"
    printf 'PROMETHEUS__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.prometheus.proxy.status_user')"
    printf 'PROMETHEUS__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.prometheus.metrics.prometheus_user')"

    printf 'RENOVATEBOT__MATEJ_PASSWORD=%s\n' "$(load_secret '.renovatebot.runwisp.admin_user')"
    printf 'RENOVATEBOT__RUNWISP_ADMIN_PASSWORD=%s\n' "$(load_secret '.renovatebot.runwisp.admin_user')"
    printf 'RENOVATEBOT__RUNWISP_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.renovatebot.metrics.prometheus_user')"
    printf 'RENOVATEBOT__RUNWISP_VIEWER_PASSWORD=%s\n' "$(load_secret '.renovatebot.runwisp.viewer_user')"
    printf 'RENOVATEBOT__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.renovatebot.metrics.prometheus_user')"
    printf 'RENOVATEBOT__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.renovatebot.proxy.status_user')"
    printf 'RENOVATEBOT__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.renovatebot.metrics.prometheus_user')"

    printf 'REPORTPORTAL__API_KEY=%s\n' "$(load_secret '.reportportal.app.api_key')"
    printf 'REPORTPORTAL__ADMIN_PASSWORD=%s\n' "$(load_secret '.reportportal.app.admin_user')"
    printf 'REPORTPORTAL__MATEJ_PASSWORD=%s\n' "$(load_secret '.reportportal.app.matej_user')"
    printf 'REPORTPORTAL__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.reportportal.app.homelab_test_user')"
    printf 'REPORTPORTAL__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.reportportal.proxy.status_user')"
    printf 'REPORTPORTAL__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.reportportal.metrics.prometheus_user')"

    printf 'SMOKEPING__MATEJ_PASSWORD=%s\n' "$(load_secret '.smokeping.app.matej_user')"
    printf 'SMOKEPING__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.smokeping.app.homelab_viewer_user')"
    printf 'SMOKEPING__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.smokeping.app.homelab_test_user')"
    printf 'SMOKEPING__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.smokeping.proxy.status_user')"
    printf 'SMOKEPING__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.smokeping.metrics.prometheus_user')"

    printf 'SMTP4DEV__MATEJ_PASSWORD=%s\n' "$(load_secret '.smtp4dev.app.matej_user')"
    printf 'SMTP4DEV__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.smtp4dev.app.homelab_viewer_user')"
    printf 'SMTP4DEV__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.smtp4dev.app.homelab_test_user')"
    printf 'SMTP4DEV__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.smtp4dev.proxy.status_user')"
    printf 'SMTP4DEV__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.smtp4dev.metrics.prometheus_user')"

    printf 'SPEEDTESTTRACKER__MATEJ_PASSWORD=%s\n' "$(load_secret '.speedtesttracker.app.matej_user')"
    printf 'SPEEDTESTTRACKER__API_KEY_READONLY=%s\n' "$(load_secret '.speedtesttracker.app.api_key_readonly')"
    printf 'SPEEDTESTTRACKER__API_KEY_WRITEONLY=%s\n' "$(load_secret '.speedtesttracker.app.api_key_writeonly')"
    printf 'SPEEDTESTTRACKER__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.speedtesttracker.proxy.status_user')"
    printf 'SPEEDTESTTRACKER__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.speedtesttracker.metrics.prometheus_user')"

    printf 'TVHEADEND__MATEJ_PASSWORD=%s\n' "$(load_secret '.tvheadend.app.matej_user')"
    printf 'TVHEADEND__STREAM_PASSWORD=%s\n' "$(load_secret '.tvheadend.app.stream_user')"
    printf 'TVHEADEND__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.tvheadend.app.homelab_test_user')"
    printf 'TVHEADEND__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.tvheadend.app.homelab_viewer_user')"
    printf 'TVHEADEND__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.tvheadend.proxy.status_user')"
    printf 'TVHEADEND__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.tvheadend.metrics.prometheus_user')"

    printf 'UNBOUND__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_unbound.proxy.status_user')"
    printf 'UNBOUND__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_unbound.metrics.prometheus_user')"

    printf 'UNBOUND_DEFAULT_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_default_1.app.matej_user')"
    printf 'UNBOUND_DEFAULT_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_default_1.app.homelab_viewer_user')"
    printf 'UNBOUND_DEFAULT_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_default_1.app.homelab_test_user')"
    printf 'UNBOUND_DEFAULT_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_default_1.metrics.prometheus_user')"
    printf 'UNBOUND_DEFAULT_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_default_1.proxy.status_user')"
    printf 'UNBOUND_DEFAULT_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_default_1.metrics.prometheus_user')"

    printf 'UNBOUND_GUESTS_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_guests_1.app.matej_user')"
    printf 'UNBOUND_GUESTS_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_guests_1.app.homelab_viewer_user')"
    printf 'UNBOUND_GUESTS_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_guests_1.app.homelab_test_user')"
    printf 'UNBOUND_GUESTS_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_guests_1.metrics.prometheus_user')"
    printf 'UNBOUND_GUESTS_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_guests_1.proxy.status_user')"
    printf 'UNBOUND_GUESTS_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_guests_1.metrics.prometheus_user')"

    printf 'UNBOUND_IOT_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_iot_1.app.matej_user')"
    printf 'UNBOUND_IOT_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_iot_1.app.homelab_viewer_user')"
    printf 'UNBOUND_IOT_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_iot_1.app.homelab_test_user')"
    printf 'UNBOUND_IOT_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_iot_1.metrics.prometheus_user')"
    printf 'UNBOUND_IOT_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_iot_1.proxy.status_user')"
    printf 'UNBOUND_IOT_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_iot_1.metrics.prometheus_user')"

    printf 'UNBOUND_MATEJ_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_matej_1.app.matej_user')"
    printf 'UNBOUND_MATEJ_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_matej_1.app.homelab_viewer_user')"
    printf 'UNBOUND_MATEJ_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_matej_1.app.homelab_test_user')"
    printf 'UNBOUND_MATEJ_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_matej_1.metrics.prometheus_user')"
    printf 'UNBOUND_MATEJ_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_matej_1.proxy.status_user')"
    printf 'UNBOUND_MATEJ_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_matej_1.metrics.prometheus_user')"

    printf 'UNBOUND_MONIKA_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_monika_1.app.matej_user')"
    printf 'UNBOUND_MONIKA_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_monika_1.app.homelab_viewer_user')"
    printf 'UNBOUND_MONIKA_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_monika_1.app.homelab_test_user')"
    printf 'UNBOUND_MONIKA_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_monika_1.metrics.prometheus_user')"
    printf 'UNBOUND_MONIKA_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_monika_1.proxy.status_user')"
    printf 'UNBOUND_MONIKA_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_monika_1.metrics.prometheus_user')"

    printf 'UNBOUND_INTERNAL_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_internal_1.app.matej_user')"
    printf 'UNBOUND_INTERNAL_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_internal_1.app.homelab_viewer_user')"
    printf 'UNBOUND_INTERNAL_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_internal_1.app.homelab_test_user')"
    printf 'UNBOUND_INTERNAL_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_internal_1.metrics.prometheus_user')"
    printf 'UNBOUND_INTERNAL_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_internal_1.proxy.status_user')"
    printf 'UNBOUND_INTERNAL_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_internal_1.metrics.prometheus_user')"

    printf 'UNBOUND_BLACKHOLE_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_1.app.matej_user')"
    printf 'UNBOUND_BLACKHOLE_1__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_1.app.homelab_viewer_user')"
    printf 'UNBOUND_BLACKHOLE_1__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_1.app.homelab_test_user')"
    printf 'UNBOUND_BLACKHOLE_1__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_1.metrics.prometheus_user')"
    printf 'UNBOUND_BLACKHOLE_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_1.proxy.status_user')"
    printf 'UNBOUND_BLACKHOLE_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_1.metrics.prometheus_user')"

    printf 'UNBOUND_DEFAULT_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_default_2.app.matej_user')"
    printf 'UNBOUND_DEFAULT_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_default_2.app.homelab_viewer_user')"
    printf 'UNBOUND_DEFAULT_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_default_2.app.homelab_test_user')"
    printf 'UNBOUND_DEFAULT_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_default_2.metrics.prometheus_user')"
    printf 'UNBOUND_DEFAULT_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_default_2.proxy.status_user')"
    printf 'UNBOUND_DEFAULT_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_default_2.metrics.prometheus_user')"

    printf 'UNBOUND_GUESTS_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_guests_2.app.matej_user')"
    printf 'UNBOUND_GUESTS_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_guests_2.app.homelab_viewer_user')"
    printf 'UNBOUND_GUESTS_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_guests_2.app.homelab_test_user')"
    printf 'UNBOUND_GUESTS_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_guests_2.metrics.prometheus_user')"
    printf 'UNBOUND_GUESTS_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_guests_2.proxy.status_user')"
    printf 'UNBOUND_GUESTS_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_guests_2.metrics.prometheus_user')"

    printf 'UNBOUND_IOT_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_iot_2.app.matej_user')"
    printf 'UNBOUND_IOT_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_iot_2.app.homelab_viewer_user')"
    printf 'UNBOUND_IOT_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_iot_2.app.homelab_test_user')"
    printf 'UNBOUND_IOT_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_iot_2.metrics.prometheus_user')"
    printf 'UNBOUND_IOT_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_iot_2.proxy.status_user')"
    printf 'UNBOUND_IOT_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_iot_2.metrics.prometheus_user')"

    printf 'UNBOUND_MATEJ_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_matej_2.app.matej_user')"
    printf 'UNBOUND_MATEJ_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_matej_2.app.homelab_viewer_user')"
    printf 'UNBOUND_MATEJ_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_matej_2.app.homelab_test_user')"
    printf 'UNBOUND_MATEJ_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_matej_2.metrics.prometheus_user')"
    printf 'UNBOUND_MATEJ_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_matej_2.proxy.status_user')"
    printf 'UNBOUND_MATEJ_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_matej_2.metrics.prometheus_user')"

    printf 'UNBOUND_MONIKA_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_monika_2.app.matej_user')"
    printf 'UNBOUND_MONIKA_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_monika_2.app.homelab_viewer_user')"
    printf 'UNBOUND_MONIKA_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_monika_2.app.homelab_test_user')"
    printf 'UNBOUND_MONIKA_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_monika_2.metrics.prometheus_user')"
    printf 'UNBOUND_MONIKA_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_monika_2.proxy.status_user')"
    printf 'UNBOUND_MONIKA_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_monika_2.metrics.prometheus_user')"

    printf 'UNBOUND_INTERNAL_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_internal_2.app.matej_user')"
    printf 'UNBOUND_INTERNAL_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_internal_2.app.homelab_viewer_user')"
    printf 'UNBOUND_INTERNAL_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_internal_2.app.homelab_test_user')"
    printf 'UNBOUND_INTERNAL_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_internal_2.metrics.prometheus_user')"
    printf 'UNBOUND_INTERNAL_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_internal_2.proxy.status_user')"
    printf 'UNBOUND_INTERNAL_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_internal_2.metrics.prometheus_user')"

    printf 'UNBOUND_BLACKHOLE_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_2.app.matej_user')"
    printf 'UNBOUND_BLACKHOLE_2__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_2.app.homelab_viewer_user')"
    printf 'UNBOUND_BLACKHOLE_2__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_2.app.homelab_test_user')"
    printf 'UNBOUND_BLACKHOLE_2__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_2.metrics.prometheus_user')"
    printf 'UNBOUND_BLACKHOLE_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_2.proxy.status_user')"
    printf 'UNBOUND_BLACKHOLE_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unbound_blackhole_2.metrics.prometheus_user')"

    printf 'UNIFICONTROLLER__HOMELAB_ADMIN_PASSWORD=%s\n' "$(load_secret '.unificontroller.app.homelab_admin_user')"
    printf 'UNIFICONTROLLER__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.unificontroller.app.homelab_viewer_user')"
    printf 'UNIFICONTROLLER__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.unificontroller.app.homelab_test_user')"
    printf 'UNIFICONTROLLER__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.unificontroller.proxy.status_user')"
    printf 'UNIFICONTROLLER__MATEJ_PASSWORD=%s\n' "$(load_secret '.unificontroller.app.matej_user')"
    printf 'UNIFICONTROLLER__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.unificontroller.metrics.prometheus_user')"

    printf 'UPTIMEKUMA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_uptimekuma.proxy.status_user')"
    printf 'UPTIMEKUMA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_uptimekuma.metrics.prometheus_user')"

    printf 'UPTIMEKUMA_1__MATEJ_PASSWORD=%s\n' "$(load_secret '.uptimekuma_1.app.matej_user')"
    printf 'UPTIMEKUMA_1__API_KEY=%s\n' "$(load_secret '.uptimekuma_1.app.api_key')"
    printf 'UPTIMEKUMA_1__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.uptimekuma_1.proxy.status_user')"
    printf 'UPTIMEKUMA_1__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.uptimekuma_1.metrics.prometheus_user')"

    printf 'UPTIMEKUMA_2__MATEJ_PASSWORD=%s\n' "$(load_secret '.uptimekuma_2.app.matej_user')"
    printf 'UPTIMEKUMA_2__API_KEY=%s\n' "$(load_secret '.uptimekuma_2.app.api_key')"
    printf 'UPTIMEKUMA_2__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.uptimekuma_2.proxy.status_user')"
    printf 'UPTIMEKUMA_2__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.uptimekuma_2.metrics.prometheus_user')"

    printf 'VAULTWARDEN__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.vaultwarden.app.homelab_test_user')"
    printf 'VAULTWARDEN__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.vaultwarden.proxy.status_user')"
    printf 'VAULTWARDEN__MATEJ_PASSWORD=%s\n' "$(load_secret '.vaultwarden.app.matej_user')"
    printf 'VAULTWARDEN__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.vaultwarden.app.homelab_viewer_user')"
    printf 'VAULTWARDEN__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.vaultwarden.metrics.prometheus_user')"

    printf 'VIKUNJA__MATEJ_PASSWORD=%s\n' "$(load_secret '.vikunja.app.matej_user')"
    printf 'VIKUNJA__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.vikunja.app.homelab_test_user')"
    printf 'VIKUNJA__PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.vikunja.metrics.prometheus_user')"
    printf 'VIKUNJA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.vikunja.proxy.status_user')"
    printf 'VIKUNJA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.vikunja.metrics.prometheus_user')"

    printf 'VNC__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.crossroad_vnc.proxy.status_user')"
    printf 'VNC__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.crossroad_vnc.metrics.prometheus_user')"

    printf 'VNC_RASPBERRY_PI_4B_4G__NOVNC_MATEJ_PASSWORD=%s\n' "$(load_secret '.vnc_raspberry_pi_4b_4g.novnc.matej_user')"
    printf 'VNC_RASPBERRY_PI_4B_4G__WAYVNC_HOMELAB_PASSWORD=%s\n' "$(load_secret '.vnc_raspberry_pi_4b_4g.wayvnc.homelab_user')"
    printf 'VNC_RASPBERRY_PI_4B_4G__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.vnc_raspberry_pi_4b_4g.proxy.status_user')"
    printf 'VNC_RASPBERRY_PI_4B_4G__MATEJ_PASSWORD=%s\n' "$(load_secret '.vnc_raspberry_pi_4b_4g.novnc.matej_user')"
    printf 'VNC_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.vnc_raspberry_pi_4b_4g.metrics.prometheus_user')"

    printf 'WIKIPEDIA__MATEJ_PASSWORD=%s\n' "$(load_secret '.kiwix_wikipedia.app.matej_user')"
    printf 'WIKIPEDIA__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.kiwix_wikipedia.app.homelab_viewer_user')"
    printf 'WIKIPEDIA__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.kiwix_wikipedia.app.homelab_test_user')"
    printf 'WIKIPEDIA__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.kiwix_wikipedia.proxy.status_user')"
    printf 'WIKIPEDIA__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.kiwix_wikipedia.metrics.prometheus_user')"

    printf 'WIKTIONARY__MATEJ_PASSWORD=%s\n' "$(load_secret '.kiwix_wiktionary.app.matej_user')"
    printf 'WIKTIONARY__HOMELAB_VIEWER_PASSWORD=%s\n' "$(load_secret '.kiwix_wiktionary.app.homelab_viewer_user')"
    printf 'WIKTIONARY__HOMELAB_TEST_PASSWORD=%s\n' "$(load_secret '.kiwix_wiktionary.app.homelab_test_user')"
    printf 'WIKTIONARY__PROXY_STATUS_PASSWORD=%s\n' "$(load_secret '.kiwix_wiktionary.proxy.status_user')"
    printf 'WIKTIONARY__PROXY_PROMETHEUS_PASSWORD=%s\n' "$(load_secret '.kiwix_wiktionary.metrics.prometheus_user')"
} >>'.secrets.env'

chmod 0400 '.secrets.env'
