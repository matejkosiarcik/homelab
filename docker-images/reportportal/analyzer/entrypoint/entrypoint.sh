#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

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

log INFO 'Waiting for OpenSearch'
# shellcheck disable=SC2016
if ! timeout 90s sh -c '
    until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
        sleep 1
    done
' sh '{url: "${ES_HOSTS}", basicAuthUsername: "${ES_USER:-}", basicAuthPassword: "${ES_PASSWORD:-}"}'; then
    log ERROR 'OpenSearch did not become available within 90 seconds'
    exit 1
fi
log INFO 'OpenSearch is available'

AMQP_PROBE_ADDRESS="${AMQP_URL#*://}"
AMQP_PROBE_ADDRESS="${AMQP_PROBE_ADDRESS%%/*}"
AMQP_PROBE_ADDRESS="${AMQP_PROBE_ADDRESS%%\?*}"
AMQP_PROBE_ADDRESS="${AMQP_PROBE_ADDRESS%%\#*}"
AMQP_PROBE_ADDRESS="${AMQP_PROBE_ADDRESS##*@}"
case "${AMQP_URL}" in
amqps://*) AMQP_PROBE_PORT=5671 ;;
*) AMQP_PROBE_PORT=5672 ;;
esac
case "${AMQP_PROBE_ADDRESS}" in
\[*\]) AMQP_PROBE_ADDRESS="${AMQP_PROBE_ADDRESS}:${AMQP_PROBE_PORT}" ;;
*:*) ;;
*) AMQP_PROBE_ADDRESS="${AMQP_PROBE_ADDRESS}:${AMQP_PROBE_PORT}" ;;
esac
export AMQP_PROBE_ADDRESS

log INFO 'Waiting for RabbitMQ'
# shellcheck disable=SC2016
if ! timeout 180s sh -c '
    until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
        sleep 1
    done
' sh '{url: "tcp://${AMQP_PROBE_ADDRESS}"}'; then
    log ERROR 'RabbitMQ did not become available within 180 seconds'
    exit 1
fi
log INFO 'RabbitMQ is available'

log INFO 'Starting ReportPortal Analyzer'
exec '/venv/bin/python' 'app/main.py'
