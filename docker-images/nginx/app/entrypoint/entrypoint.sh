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

certificate_hash() {
    certificate_public_key="$(openssl x509 -in '/homelab/certs/letsencrypt/fullchain.pem' -pubkey -noout 2>/dev/null)" || return 1
    key_public_key="$(openssl pkey -in '/homelab/certs/letsencrypt/privkey.pem' -pubout 2>/dev/null)" || return 1
    [ "${certificate_public_key}" = "${key_public_key}" ] || return 1
    sha256sum '/homelab/certs/letsencrypt/fullchain.pem' '/homelab/certs/letsencrypt/privkey.pem'
}

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'

# Check mounted directories for correct mode
check_volume_directory 'ro' '/homelab/certs/letsencrypt'
check_volume_directory 'rw' '/homelab/logs/healthcheck'
check_volume_directory 'rw' '/homelab/run/nginx-status-socket'

# Configure the external host and port for redirects and forwarding
host="${HOMELAB_APP_EXTERNAL_DOMAIN-}"
if ! printf '%s:' "${host}" | LC_ALL=C awk 'NR > 1 || $0 !~ /^[a-zA-Z0-9][a-zA-Z0-9.-]*:$/ { exit 1 } END { if (NR != 1) exit 1 }'; then
    log ERROR 'invalid HOMELAB_APP_EXTERNAL_DOMAIN'
    exit 1
fi
http_host="${host}"
case "${HOMELAB_ENV-}" in
prod) port='443' ;;
dev)
    port='8443'
    http_host="${host}:8080"
    host="${host}:8443"
    ;;
*)
    log ERROR 'invalid HOMELAB_ENV'
    exit 1
    ;;
esac
HOMELAB_NGINX_EXTERNAL_HOST="${host}"
HOMELAB_NGINX_HTTPS_PORT="${port}"
HOMELAB_NGINX_HTTP_EXTERNAL_HOST="${http_host}"
HOMELAB_NGINX_FORCE_HTTP='0'
if [ "${HOMELAB_FORCE_PROTOCOL-}" = 'HTTP' ]; then
    HOMELAB_NGINX_FORCE_HTTP='1'
fi
export HOMELAB_NGINX_EXTERNAL_HOST HOMELAB_NGINX_HTTPS_PORT HOMELAB_NGINX_HTTP_EXTERNAL_HOST HOMELAB_NGINX_FORCE_HTTP

# Fill environment placeholders in the nginx config
log INFO 'Filling env placeholders in config'
config_in='/etc/nginx/nginx.conf'
config_out='/tmp/nginx/nginx.conf'
(
    umask 077
    envsubst -no-digit -no-unset -no-empty -i "${config_in}" -o "${config_out}" || {
        log ERROR "$(printf 'An error happened during processing of %s to %s' "${config_in}" "${config_out}")"
        exit 1
    }
    chmod 0600 "${config_out}"
)

# Wait for the certificate and key written by Certificator
log INFO 'Waiting for certificates before starting'
# shellcheck disable=SC2016
if timeout 90s sh -c '
    set -euf
    until certificate_public_key="$(openssl x509 -in "/homelab/certs/letsencrypt/fullchain.pem" -pubkey -noout 2>/dev/null)" &&
        key_public_key="$(openssl pkey -in "/homelab/certs/letsencrypt/privkey.pem" -pubout 2>/dev/null)" &&
        [ "${certificate_public_key}" = "${key_public_key}" ] &&
        sha256sum "/homelab/certs/letsencrypt/fullchain.pem" "/homelab/certs/letsencrypt/privkey.pem" >/dev/null 2>&1; do
        sleep 1
    done
'; then
    true
else
    timeout_status="${?}"
    log ERROR 'Timeout error: nginx certificate and key did not become available'
    exit "${timeout_status}"
fi
last_hash="$(certificate_hash)"

log INFO 'Validating nginx config'
if ! nginx -t -c '/tmp/nginx/nginx.conf'; then
    log ERROR 'nginx config is not valid'
    exit 1
fi
log INFO 'Nginx config valid'

# Start nginx
log INFO 'Starting nginx'
nginx -c '/tmp/nginx/nginx.conf' -g 'daemon off;' &
nginx_pid="${!}"

# Watch certificate changes and reload nginx after validation
events_fifo='/tmp/nginx/certificate-events'
watcher_status='/tmp/nginx/certificate-watcher.log'
watcher_failed='/tmp/nginx/certificate-watcher-failed'
rm -f "${events_fifo}" "${watcher_status}" "${watcher_failed}"
mkfifo "${events_fifo}"
inotifywait --monitor --event modify --event close_write --event create --event moved_to --format '%w%f' --include '(fullchain|privkey)\.pem$' '/homelab/certs/letsencrypt' >"${events_fifo}" 2>"${watcher_status}" &
inotify_pid="${!}"
(
    while IFS= read -r _; do
        sleep 1
        while :; do
            if ! current_hash="$(certificate_hash)"; then
                sleep 5
                continue
            fi
            if [ "${current_hash}" = "${last_hash}" ]; then
                break
            fi
            if ! nginx -t -c '/tmp/nginx/nginx.conf'; then
                log ERROR 'Certificate reload validation failed'
                sleep 5
                continue
            fi
            if ! kill -HUP "${nginx_pid}"; then
                log ERROR 'Certificate reload failed'
                sleep 5
                continue
            fi
            last_hash="${current_hash}"
            log INFO 'Reloaded nginx after certificate change'
            break
        done
    done
    log ERROR 'Certificate watcher exited unexpectedly'
    : >"${watcher_failed}"
    kill -QUIT "${nginx_pid}" 2>/dev/null || true
) <"${events_fifo}" &
watcher_pid="${!}"

# Stop the watcher and gracefully shut down nginx on termination
# shellcheck disable=SC2317,SC2329
cleanup() {
    kill "${watcher_pid}" 2>/dev/null || true
    kill "${inotify_pid}" 2>/dev/null || true
    wait "${watcher_pid}" 2>/dev/null || true
    wait "${inotify_pid}" 2>/dev/null || true
    rm -f "${events_fifo}" "${watcher_status}" "${watcher_failed}"
}
# shellcheck disable=SC2317,SC2329
stop_nginx() {
    trap - TERM INT
    if kill -QUIT "${nginx_pid}" && wait "${nginx_pid}"; then
        exit 0
    fi
    exit 1
}
trap cleanup EXIT
trap stop_nginx TERM INT

# Recheck certificates after the watch is established
while ! grep -Fxq 'Watches established.' "${watcher_status}" 2>/dev/null; do
    if ! kill -0 "${inotify_pid}" 2>/dev/null; then
        log ERROR 'Certificate watcher failed to start'
        cat "${watcher_status}" >&2
        kill -QUIT "${nginx_pid}" 2>/dev/null || true
        wait "${nginx_pid}" || true
        exit 1
    fi
    sleep 1
done
printf '%s\n' 'initial' >"${events_fifo}"

if wait "${nginx_pid}" && [ ! -e "${watcher_failed}" ]; then
    exit 0
fi
exit 1
