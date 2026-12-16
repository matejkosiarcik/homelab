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

if [ "${HOMELAB_ENV}" = 'dev' ]; then
    domain="${HOMELAB_APP_EXTERNAL_DOMAIN}"
    subject_domain="${domain}"
else
    domain='matejhome.com'
    subject_domain="*.${domain}"
fi

load_certificate='0'
certificate_file='/homelab/certs/letsencrypt/fullchain.pem'
if [ -e "${certificate_file}" ]; then
    if [ "$(openssl x509 -noout -subject -in "${certificate_file}" | sed --regexp-extended 's~^.*CN\s*=\s*([a-zA-Z0-9*.]+).*$~\1~')" != "${subject_domain}" ]; then
        log INFO 'Loading certificate (previous certificate has wrong domain)'
        load_certificate='1'
    elif ! openssl x509 -checkend "$((60 * 60 * 24 * 30))" -noout -in "${certificate_file}" >'/dev/null'; then
        log INFO 'Loading certificate (previous certificate is about to expire)'
        load_certificate='1'
    elif [ "${HOMELAB_ENV}" = 'prod' ] && [ "$(openssl x509 -noout -issuer -in "${certificate_file}" | sed --regexp-extended 's~^issuer=~~')" = "$(openssl x509 -noout -subject -in "${certificate_file}" | sed --regexp-extended 's~^subject=~~')" ]; then
        log INFO 'Loading certificate (previous certificate is self-signed)'
        load_certificate='1'
    fi
else
    log INFO 'Loading certificate (previous certificate not found)'
    load_certificate='1'
fi
if [ "${load_certificate}" != '1' ]; then
    log INFO 'Existing certificate is valid'
    exit 0
fi

get_dev_certificate() {
    log INFO 'Creating self-signed certificates'
    tmpdir="$(mktemp -d)"

    # Create new certificates
    openssl_subj="/C=SK/ST=Slovakia/L=Bratislava/O=Home/OU=Homelab/CN=${subject_domain}"
    openssl genrsa -out "${tmpdir}/privkey.pem" 4096
    openssl req -sha256 -new -key "${tmpdir}/privkey.pem" -out "${tmpdir}/certificate.pem" -subj "${openssl_subj}"
    if [ "${HOMELAB_ENV}" = 'dev' ]; then
        subject_alt_names="DNS:${domain},DNS:localhost,IP:127.0.0.1"
    else
        subject_alt_names="DNS:${domain},DNS:${subject_domain}"
    fi
    printf '%s\n' "subjectAltName=${subject_alt_names}" >"${tmpdir}/extensions.cnf"
    openssl x509 -req -sha256 -days 365 -in "${tmpdir}/certificate.pem" -signkey "${tmpdir}/privkey.pem" -extfile "${tmpdir}/extensions.cnf" -out "${tmpdir}/fullchain.pem"

    rm "${tmpdir}/extensions.cnf"

    # Copy certificates to proper directory
    mkdir -p '/homelab/certs/letsencrypt'
    find '/homelab/certs/letsencrypt' -mindepth 1 -maxdepth 1 -exec rm --recursive --force {} \;
    find "${tmpdir}" -mindepth 1 -maxdepth 1 -type f -exec sh -c 'mv "${1}" "/homelab/certs/letsencrypt/$(basename "${1}")"' - {} \;

    # Cleanup
    rm --recursive --force "${tmpdir}"
}

get_prod_certificate() {
    log INFO 'Downloading certificates from certbot'
    tmpdir="$(mktemp -d)"

    # Download certificates
    curl --fail --silent --show-error --retry 2 --retry-connrefused --retry-max-time 10 --user "homelab-viewer:${CERTBOT_HOMELAB_VIEWER_PASSWORD}" \
        --output "${tmpdir}/certificate.tar.xz" \
        'https://certbot.matejhome.com/files/download/certificate.tar.xz'

    # Extract certificates
    mkdir -p "${tmpdir}/certs"
    tar -xJf "${tmpdir}/certificate.tar.xz" -C "${tmpdir}/certs" --strip-components=1

    # Copy certificates to proper directory
    mkdir -p '/homelab/certs/letsencrypt'
    find '/homelab/certs/letsencrypt' -mindepth 1 -maxdepth 1 -exec rm --recursive --force {} \;
    find "${tmpdir}/certs" -mindepth 1 -maxdepth 1 -type f -exec sh -c 'mv "${1}" "/homelab/certs/letsencrypt/$(basename "${1}")"' - {} \;

    # Cleanup
    rm --recursive --force "${tmpdir}"
}

check_certbot_availability() {
    log INFO 'Checking certbot availability'
    export CERTBOT_HOMELAB_VIEWER_PASSWORD
    # shellcheck disable=SC2016
    if timeout 60s sh -c '
        set -euf
        until curl --fail --silent --show-error --retry 2 --retry-connrefused --retry-max-time 10 --user "homelab-viewer:${CERTBOT_HOMELAB_VIEWER_PASSWORD}" \
            --output "/dev/null" \
            "https://certbot.matejhome.com/files/download/certificate.tar.xz"; do
            sleep 5
        done
    '; then
        true
    else
        timeout_status="${?}"
        log ERROR 'Timeout error: Certbot did not become available'
        return "${timeout_status}"
    fi
}

if [ "${HOMELAB_ENV}" = 'prod' ]; then
    # Get production certificate if available, otherwise create temporary development certificate
    if check_certbot_availability; then
        get_prod_certificate
    else
        get_dev_certificate
    fi
else
    log INFO 'Creating self-signed certificates'
    get_dev_certificate
fi
