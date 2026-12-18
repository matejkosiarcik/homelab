#!/bin/sh
set -euf

# Define portable datetime format
date_supports_milliseconds="$(busybox date '+%3N')"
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
    log_timestamp="$(busybox date -u "${datetime_format}")"
    printf '%s\n' "${*}" | while IFS= read -r log_message; do
        printf '%s [%s]: %s\n' "${log_timestamp}" "${log_level}" "${log_message}"
    done >&2
}

script_dir="$(busybox dirname "${0}")"

if [ -n "${MINIO_URL+x}" ]; then
    minio_url="${MINIO_URL}"
elif [ -e '/.dockerenv' ]; then
    minio_url='http://app:9000'
else
    minio_url='https://localhost:8443'
fi

MC_QUIET='1'
export MC_QUIET
MC_INSECURE='1'
export MC_INSECURE

# Wait for minio to start
log INFO 'Waiting for minio deployment'
# shellcheck disable=SC2016
if MINIO_PROBE_URL="${minio_url}/minio/health/live" busybox timeout 30s busybox sh -c '
    set -euf
    until healthcheck --endpoint "${1}"; do
        busybox sleep 1
    done
    busybox sleep 1
' sh '{url: "${MINIO_PROBE_URL}", noRedirect: true}'; then
    true
else
    timeout_status="${?}"
    log ERROR "Timeout error: MinIO deployment did not become available at ${minio_url}"
    exit "${timeout_status}"
fi
log INFO 'MinIO deployment available'

mc alias set minio "${minio_url}" 'matej' "${MINIO_MATEJ_PASSWORD}"
mc ping minio --exit

mc admin user add minio 'homelab-writer' "${MINIO_HOMELAB_WRITER_PASSWORD}"
mc admin policy attach minio readwrite --user 'homelab-writer'

mc admin user add minio 'homelab-viewer' "${MINIO_HOMELAB_VIEWER_PASSWORD}"
mc admin policy attach minio readonly --user 'homelab-viewer'

mc admin user add minio 'homelab-test' "${MINIO_HOMELAB_TEST_PASSWORD}"
mc admin policy attach minio readonly --user 'homelab-test'

# Create new buckets
while read -r bucket; do
    if ! (mc ls minio | busybox grep "${bucket}/" >'/dev/null'); then
        mc mb "minio/${bucket}"
    fi
done <"${script_dir}/plain-buckets.txt"
while read -r bucket; do
    if ! (mc ls minio | busybox grep "${bucket}/" >'/dev/null'); then
        mc mb --with-versioning "minio/${bucket}"
    fi
done <"${script_dir}/versioned-buckets.txt"
