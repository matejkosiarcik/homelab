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

git_root_dir="$(git rev-parse --show-toplevel)"

LANG=en_US.UTF-8
export LANG
LANGUAGE=en_US.UTF-8
export LANGUAGE
LC_ALL=en_US.UTF-8
export LC_ALL
LC_CTYPE=en_US.UTF-8
export LC_CTYPE

mode=''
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
    *)
        log ERROR "$(printf 'Unknown argument %s' "${1}")"
        exit 1
        ;;
    esac
done

initial_output="$(mktemp -d)"
printf 'secret-name,secret-value\n' >"${initial_output}/.secrets.csv"

# shellcheck source=/dev/null
. "${git_root_dir}/docker-images/.shared/build-utils/parse-app-entry-utils.sh"

app_dir_path="${PWD}"
app_type="$(get_app_type "${app_dir_path}")"
app_full_name_machine="$(get_app_full_name_machine "${app_dir_path}")"
app_full_name_key="$(printf '%s' "${app_full_name_machine}" | tr '-' '_')"
app_domain="$(get_app_domain "${app_dir_path}")"
# server_name_machine="$(get_server_name_machine "${app_dir_path}")"
# server_name_key="$(printf '%s' "${server_name_machine}" | tr '-' '_')"

tmpdir="$(mktemp -d)"

# Set SOPS decryption key file
SOPS_AGE_KEY_FILE="${git_root_dir}/secrets/key.txt"
export SOPS_AGE_KEY_FILE

if [ "${GITHUB_ACTIONS:-}" = 'true' ] || [ "${CIRCLECI:-}" = 'true' ] || [ "${CI:-}" = '1' ] || [ "${CI:-}" = 'true' ]; then
    true # Check skipped on CI
elif [ ! -e "${SOPS_AGE_KEY_FILE}" ]; then
    log ERROR 'SOPS_AGE_KEY_FILE not found'
    exit 1
fi

# Load custom docker compose overrides if available
if [ -f "${PWD}/config/compose.env" ]; then
    # shellcheck source=/dev/null
    . "${PWD}/config/compose.env"
fi
if [ -f "${PWD}/config/compose-${mode}.env" ]; then
    # shellcheck source=/dev/null
    . "${PWD}/config/compose-${mode}.env"
fi

load_secret() {
    # ${1} - yq query
    # ${2} - behaviour for dev environment

    if [ "${#}" -lt 2 ]; then
        log ERROR "$(printf 'Missing arguments for load_secret() function, got: %s' "${#}")"
        exit 1
    fi

    if [ "${GITHUB_ACTIONS:-}" = 'true' ] || [ "${CIRCLECI:-}" = 'true' ] || [ "${CI:-}" = '1' ] || [ "${CI:-}" = 'true' ]; then
        main_secret='N/A'

        # Add fallback for Dozzle private key/certificate for CI/CD pipelines
        if [ "${1}" = '.dozzle.agent.key' ]; then
            tmpdir_dozzle_agent_cert="$(mktemp -d "${tmpdir}/dozzle-agent.XXXXXX")"
            openssl genpkey -algorithm RSA -out "${tmpdir_dozzle_agent_cert}/key.pem" -pkeyopt rsa_keygen_bits:4096
            openssl req -new -sha256 -key "${tmpdir_dozzle_agent_cert}/key.pem" -out "${tmpdir_dozzle_agent_cert}/request.csr" -subj "/C=SK/ST=Slovakia/L=Bratislava/O=Homelab"
            openssl x509 -req -sha256 -in "${tmpdir_dozzle_agent_cert}/request.csr" -signkey "${tmpdir_dozzle_agent_cert}/key.pem" -out "${tmpdir_dozzle_agent_cert}/cert.pem" -days 3650
            main_secret="$(base64 -w 0 <"${tmpdir_dozzle_agent_cert}/key.pem")"
            rm --recursive --force "${tmpdir_dozzle_agent_cert}"
        elif [ "${1}" = '.dozzle.agent.cert' ]; then
            tmpdir_dozzle_agent_cert="$(mktemp -d "${tmpdir}/dozzle-agent.XXXXXX")"
            openssl genpkey -algorithm RSA -out "${tmpdir_dozzle_agent_cert}/key.pem" -pkeyopt rsa_keygen_bits:4096
            openssl req -new -sha256 -key "${tmpdir_dozzle_agent_cert}/key.pem" -out "${tmpdir_dozzle_agent_cert}/request.csr" -subj "/C=SK/ST=Slovakia/L=Bratislava/O=Homelab"
            openssl x509 -req -sha256 -in "${tmpdir_dozzle_agent_cert}/request.csr" -signkey "${tmpdir_dozzle_agent_cert}/key.pem" -out "${tmpdir_dozzle_agent_cert}/cert.pem" -days 3650
            main_secret="$(base64 -w 0 <"${tmpdir_dozzle_agent_cert}/cert.pem")"
            rm --recursive --force "${tmpdir_dozzle_agent_cert}"
        fi
    else
        main_secret="$(sops --decrypt --config "${git_root_dir}/secrets/.sops.yml" "${git_root_dir}/secrets/secrets.enc.yml" | yq -r "${1}")"
        if [ "${main_secret}" = '' ] || [ "${main_secret}" = 'null' ] || [ "${main_secret}" = 'undefined' ]; then
            log ERROR "$(printf 'Could not load secret "%s"' "${1}")"
            exit 1
        fi
    fi

    if [ "${mode}" = 'dev' ] && [ "${2}" = 'dev=empty' ]; then
        printf '\n'
        return
    fi

    if [ "${mode}" = 'dev' ] && [ "${2}" = 'dev=default' ]; then
        printf 'Password123.\n'
        return
    fi

    if [ "${mode}" = 'dev' ] && [ "${2}" = 'dev=real' ]; then
        printf '%s\n' "${main_secret}"
        return
    fi

    if [ "${mode}" = 'dev' ] && printf '%s' "${2}" | grep --extended-regexp '^dev=value=.+$' >'/dev/null' 2>&1; then
        fallback_secret="$(printf '%s' "${2}" | sed --regexp-extended 's~^dev=value=~~')"
        printf '%s\n' "${fallback_secret}"
        return
    fi

    if [ "${mode}" = 'dev' ]; then
        log ERROR "$(printf 'Unknown dev value: %s' "${2}")"
        return
    fi

    printf '%s\n' "${main_secret}"
}

healthchecks_ping_key="$(load_secret '.healthchecks.app.ping_key' dev=empty)"

write_healthcheck_url() {
    # ${1} - app name
    # ${2} - container name

    if [ "${healthchecks_ping_key}" = '' ]; then
        healthcheck_url=''
    else
        healthcheck_url="https://healthchecks.matejhome.com/ping/${healthchecks_ping_key}/${1}-${2}"
    fi

    printf 'HOMELAB_HEALTHCHECK_URL="%s"\n' "${healthcheck_url}" >>"${initial_output}/${2}.env"
    printf 'healthchecks-url-%s,%s\n' "${2}" "${healthcheck_url}" >>"${initial_output}/.secrets.csv"
}

write_http_auth_user() {
    # ${1} - username
    # ${2} - password
    # ${3} - file

    tmpdir_htpasswd="$(mktemp -d)"
    printf '%s' "${2}" | chronic htpasswd -c -B -i "${tmpdir_htpasswd}/file.htpasswd" "${1}"
    cat "${tmpdir_htpasswd}/file.htpasswd" >>"${initial_output}/${3}.htpasswd"
}

hash_password_bcrypt() {
    # ${1} - password
    # returns password on stdout

    printf '%s' "${1}" | chronic htpasswd -c -B -i "${tmpdir}/bcrypt-password-placeholder.txt" 'placeholder'
    sed --regexp-extended 's~^placeholder:~~' <"${tmpdir}/bcrypt-password-placeholder.txt"
    rm --force "${tmpdir}/bcrypt-password-placeholder.txt"
}

write_default_proxy_users() {
    # ${1} - app name

    proxy_status_password="$(load_secret ".${1}.proxy.status_user" dev=default)"
    write_http_auth_user status "${proxy_status_password}" proxy-status
    printf 'PROXY_STATUS_PASSWORD="%s"\n' "${proxy_status_password}" >>"${initial_output}/apache-prometheus-exporter.env"
    printf 'proxy-status,%s\n' "${proxy_status_password}" >>"${initial_output}/.secrets.csv"

    proxy_prometheus_password="$(load_secret ".${1}.metrics.prometheus_user" dev=default)"
    write_http_auth_user prometheus "${proxy_prometheus_password}" proxy-prometheus
    printf 'proxy-prometheus,%s\n' "${proxy_prometheus_password}" >>"${initial_output}/.secrets.csv"

    # Make sure some common secrets exist for all apps
    if [ ! -e "${initial_output}/prometheus.htpasswd" ]; then
        touch "${initial_output}/prometheus.htpasswd"
    fi
}

write_certificator_users() {
    # No arguments

    certbot_certificator_password="$(load_secret '.certbot.app.certificator_user' dev=real)"
    printf 'CERTBOT_CERTIFICATOR_PASSWORD="%s"\n' "${certbot_certificator_password}" >>"${initial_output}/certificator.env"

    certbot_homelab_viewer_password="$(load_secret '.certbot.app.homelab_viewer_user' dev=real)"
    printf 'CERTBOT_HOMELAB_VIEWER_PASSWORD="%s"\n' "${certbot_homelab_viewer_password}" >>"${initial_output}/certificator.env"
}

write_postgres_cert() {
    hostname="${1}"
    outdir="${2}"

    mkdir -p "${outdir}"
    openssl req -new -x509 -newkey rsa:4096 -sha256 -days 3650 -nodes -text \
        -out "${outdir}/postgres.crt" \
        -keyout "${outdir}/postgres.key" \
        -subj "/CN=${hostname}" \
        -addext "subjectAltName=DNS:${hostname}"
}

write_mtls_ca() {
    role="${1}"
    hostname="${2}"
    outdir="${3}"
    tmpdir2="$(mktemp -d "${tmpdir}/mtls.XXXXXX")"

    # Create the CA
    openssl req -x509 -newkey rsa:4096 -noenc -sha256 -days 3650 \
        -subj "/CN=mTLS CA for ${role} ${hostname}" \
        -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
        -addext 'keyUsage=critical,keyCertSign,cRLSign' \
        -keyout "${tmpdir2}/ca.key" \
        -out "${tmpdir2}/ca.crt"

    mkdir -p "${outdir}"
    cp "${tmpdir2}/ca.crt" "${tmpdir2}/ca.key" "${outdir}/"
    rm --recursive --force "${tmpdir2}"
}

write_mtls_cert_for_server() {
    server_hostname="${1}"
    outdir="${2}"
    tmpdir2="$(mktemp -d "${tmpdir}/mtls.XXXXXX")"
    cp -R "${outdir}/." "${tmpdir2}/"

    # Create the stunnel server key and certificate request
    openssl req -new -newkey rsa:4096 -noenc -sha256 \
        -subj "/CN=${server_hostname}" \
        -addext 'basicConstraints=critical,CA:FALSE' \
        -addext 'keyUsage=critical,digitalSignature' \
        -addext 'extendedKeyUsage=serverAuth' \
        -addext "subjectAltName=DNS:${server_hostname}" \
        -keyout "${tmpdir2}/server.key" \
        -out "${tmpdir2}/server.csr"

    # Sign the server certificate
    openssl x509 -req \
        -in "${tmpdir2}/server.csr" \
        -CA "${tmpdir2}/ca.crt" \
        -CAkey "${tmpdir2}/ca.key" \
        -CAcreateserial -days 365 -sha256 -copy_extensions copy \
        -out "${tmpdir2}/server.crt"

    openssl verify -CAfile "${tmpdir2}/ca.crt" -purpose sslserver -verify_hostname "${server_hostname}" "${tmpdir2}/server.crt"

    mkdir -p "${outdir}"
    cp "${tmpdir2}/server.crt" "${tmpdir2}/server.key" "${outdir}/"
    rm --recursive --force "${tmpdir2}"
}

write_mtls_cert_for_client() {
    client_hostname="${1}"
    outdir="${2}"
    ca_dir="${3:-${outdir}}"
    tmpdir2="$(mktemp -d "${tmpdir}/mtls.XXXXXX")"
    cp "${ca_dir}/ca.crt" "${ca_dir}/ca.key" "${tmpdir2}/"

    # Create the client key and certificate request
    openssl req -new -newkey rsa:4096 -noenc -sha256 \
        -subj "/CN=${client_hostname}" \
        -addext 'basicConstraints=critical,CA:FALSE' \
        -addext 'keyUsage=critical,digitalSignature' \
        -addext 'extendedKeyUsage=clientAuth' \
        -keyout "${tmpdir2}/client.key" \
        -out "${tmpdir2}/client.csr"

    # Sign the client certificate
    openssl x509 -req \
        -in "${tmpdir2}/client.csr" \
        -CA "${tmpdir2}/ca.crt" \
        -CAkey "${tmpdir2}/ca.key" \
        -CAcreateserial -days 365 -sha256 -copy_extensions copy \
        -out "${tmpdir2}/client.crt"

    openssl verify -CAfile "${tmpdir2}/ca.crt" -purpose sslclient "${tmpdir2}/client.crt"

    mkdir -p "${outdir}"
    cp "${tmpdir2}/client.crt" "${tmpdir2}/client.key" "${outdir}/"
    rm --recursive --force "${tmpdir2}"
}

case "${app_type}" in
actualbudget)
    # Preload #
    admin_password="$(load_secret ".${app_full_name_key}.app.admin_user" dev=default)"

    # App #
    printf 'admin,%s\n' "${admin_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

adventurelog)
    # Preload #
    monika_password="$(load_secret ".${app_full_name_key}.app.monika_user" dev=default)"
    django_password="$(load_secret ".${app_full_name_key}.app.django_admin_user" dev=default)"
    secret_key="$(load_secret ".${app_full_name_key}.app.secret_key" "dev=value=$(openssl rand -hex 32)")"
    postgis_password="$(load_secret ".${app_full_name_key}.postgis.user" dev=default)"
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"

    # App #
    printf 'monika,%s\n' "${monika_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    printf 'DJANGO_ADMIN_PASSWORD="%s"\n' "${django_password}" >>"${initial_output}/app-backend.env"
    printf 'django-admin,%s\n' "${django_password}" >>"${initial_output}/.secrets.csv"

    printf 'SECRET_KEY="%s"\n' "${secret_key}" >>"${initial_output}/app-backend.env"
    printf 'secret-key,%s\n' "${secret_key}" >>"${initial_output}/.secrets.csv"

    # Postgis #
    printf 'PGPASSWORD="%s"\n' "${postgis_password}" >>"${initial_output}/app-backend.env"
    printf 'POSTGRES_PASSWORD="%s"\n' "${postgis_password}" >>"${initial_output}/postgis.env"
    printf 'postgis,%s\n' "${postgis_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

bentopdf)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

certbot)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    certbot_certificator_password="$(load_secret ".${app_full_name_key}.app.certificator_user" dev=default)"
    certbot_homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${certbot_homelab_viewer_password}" prometheus
    certbot_homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    certbot_public_email="$(load_secret ".${app_full_name_key}.websupport.public_email" dev=real)"
    websupport_api_key="$(load_secret ".${app_full_name_key}.websupport.api_key" dev=real)"
    websupport_api_secret="$(load_secret ".${app_full_name_key}.websupport.api_secret" dev=real)"
    websupport_service_id="$(load_secret ".${app_full_name_key}.websupport.service_id" dev=real)"

    # App #
    write_healthcheck_url "${app_full_name_machine}" app

    write_http_auth_user matej "${matej_password}" users-viewers
    write_http_auth_user matej "${matej_password}" users-admins
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user certificator "${certbot_certificator_password}" users-viewers
    printf 'certificator,%s\n' "${certbot_certificator_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-viewer "${certbot_homelab_viewer_password}" users-viewers
    printf 'homelab-viewer,%s\n' "${certbot_homelab_viewer_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-test "${certbot_homelab_test_password}" users-viewers
    printf 'homelab-test,%s\n' "${certbot_homelab_test_password}" >>"${initial_output}/.secrets.csv"

    printf 'CERTBOT_PUBLIC_EMAIL="%s"\n' "${certbot_public_email}" >>"${initial_output}/app.env"
    printf 'public-email,%s\n' "${certbot_public_email}" >>"${initial_output}/.secrets.csv"

    printf 'WEBSUPPORT_API_KEY="%s"\n' "${websupport_api_key}" >>"${initial_output}/app.env"
    printf 'websupport-api-key,%s\n' "${websupport_api_key}" >>"${initial_output}/.secrets.csv"

    printf 'WEBSUPPORT_API_SECRET="%s"\n' "${websupport_api_secret}" >>"${initial_output}/app.env"
    printf 'websupport-api-secret,%s\n' "${websupport_api_secret}" >>"${initial_output}/.secrets.csv"

    printf 'WEBSUPPORT_SERVICE_ID="%s"\n' "${websupport_service_id}" >>"${initial_output}/app.env"
    printf 'websupport-service-id,%s\n' "${websupport_service_id}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${certbot_homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${certbot_homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

changedetection)
    # Preload #
    admin_password="$(load_secret ".${app_full_name_key}.app.admin_user" dev=default)"

    # App #
    printf 'admin,%s\n' "${admin_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

crossroad)
    # Apache #
    write_default_proxy_users "${app_full_name_key}"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

dawarich)
    # Preload #
    app_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"
    decryptor_key="$(load_secret ".${app_full_name_key}.decryptor.secret_key" "dev=value=$(openssl rand -hex 16)")"
    postgis_password="$(load_secret ".${app_full_name_key}.postgis.user" dev=default)"
    redis_password="$(load_secret ".${app_full_name_key}.redis.user" dev=default)"
    redis_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"
    redis_exporter_password="$(load_secret ".${app_full_name_key}.redis.exporter_user" dev=default)"
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    matej_api_key="$(load_secret ".${app_full_name_key}.app.matej_api_key" dev=empty)"
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    secret_key_base="$(load_secret ".${app_full_name_key}.app.secret_key_base" dev=default)"

    # App #
    printf 'matej-api-key,%s\n' "${matej_api_key}" >>"${initial_output}/.secrets.csv"
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user prometheus "${app_prometheus_password}" prometheus
    printf 'app-prometheus,%s\n' "${app_prometheus_password}" >>"${initial_output}/.secrets.csv"

    printf 'secret-key-base,%s\n' "${secret_key_base}" >>"${initial_output}/.secrets.csv"
    printf 'SECRET_KEY_BASE="%s"\n' "${secret_key_base}" >>"${initial_output}/app.env"

    # Decryptor #
    printf 'WEBUI_SECRET_KEY="%s"\n' "${decryptor_key}" >>"${initial_output}/app.env"
    printf 'SECRET_KEY="%s"\n' "${decryptor_key}" >>"${initial_output}/decryptor.env"
    printf 'secret-key,%s\n' "${decryptor_key}" >>"${initial_output}/.secrets.csv"

    # Postgis #
    printf 'DATABASE_PASSWORD="%s"\n' "${postgis_password}" >>"${initial_output}/app.env"
    printf 'POSTGRES_PASSWORD="%s"\n' "${postgis_password}" >>"${initial_output}/postgis.env"
    printf 'postgis,%s\n' "${postgis_password}" >>"${initial_output}/.secrets.csv"

    # Redis #
    printf 'REDIS_PASSWORD="%s"\n' "${redis_password}" >>"${initial_output}/redis.env"
    printf 'REDIS_EXPORTER_PASSWORD="%s"\n' "${redis_exporter_password}" >>"${initial_output}/redis.env"
    printf 'REDIS_PASSWORD="%s"\n' "${redis_exporter_password}" >>"${initial_output}/redis-prometheus-exporter.env"
    write_http_auth_user prometheus "${redis_prometheus_password}" redis-prometheus
    write_http_auth_user matej "${matej_password}" redis-prometheus
    printf 'redis-prometheus,%s\n' "${redis_prometheus_password}" >>"${initial_output}/.secrets.csv"
    printf 'REDIS_PASSWORD="%s"\n' "${redis_password}" >>"${initial_output}/app.env"
    printf 'redis,%s\n' "${redis_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

dockercache)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    http_secret="$(load_secret ".${app_full_name_key}.app.http_secret" "dev=value=$(openssl rand -hex 16)")"
    redis_password="$(load_secret ".${app_full_name_key}.redis.user" dev=default)"
    redis_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"
    redis_exporter_password="$(load_secret ".${app_full_name_key}.redis.exporter_user" dev=default)"

    # App #
    printf 'REGISTRY_HTTP_SECRET="%s"\n' "${http_secret}" >>"${initial_output}/app.env"
    printf 'REGISTRY_PROXY_USERNAME=""\n' >>"${initial_output}/app.env"
    printf 'REGISTRY_PROXY_PASSWORD=""\n' >>"${initial_output}/app.env"

    # Redis #
    printf 'REDIS_PASSWORD="%s"\n' "${redis_password}" >>"${initial_output}/redis.env"
    printf 'REDIS_EXPORTER_PASSWORD="%s"\n' "${redis_exporter_password}" >>"${initial_output}/redis.env"
    printf 'REDIS_PASSWORD="%s"\n' "${redis_exporter_password}" >>"${initial_output}/redis-prometheus-exporter.env"
    write_http_auth_user prometheus "${redis_prometheus_password}" redis-prometheus
    write_http_auth_user matej "${matej_password}" redis-prometheus
    printf 'redis-prometheus,%s\n' "${redis_prometheus_password}" >>"${initial_output}/.secrets.csv"
    printf 'REDIS_PASSWORD="%s"\n' "${redis_password}" >>"${initial_output}/app.env"
    printf 'redis,%s\n' "${redis_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

dockerstats)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    app_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"
    docker_sockguard_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"

    # App #
    write_http_auth_user matej "${matej_password}" users-viewers
    write_http_auth_user matej "${matej_password}" users-admins
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-viewer "${homelab_viewer_password}" users-viewers
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-test "${homelab_test_password}" users-viewers
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user prometheus "${app_prometheus_password}" prometheus
    printf 'app-prometheus,%s\n' "${app_prometheus_password}" >>"${initial_output}/.secrets.csv"

    # Docker Sockguard #
    write_http_auth_user prometheus "${docker_sockguard_prometheus_password}" docker-sockguard-prometheus
    write_http_auth_user matej "${matej_password}" docker-sockguard-prometheus
    printf 'docker-sockguard-prometheus,%s\n' "${docker_sockguard_prometheus_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

donetick)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    jwt_secret="$(load_secret ".${app_full_name_key}.app.jwt_secret" "dev=value=$(openssl rand -base64 32 | base64 -w 0)")"

    # App #
    printf 'DT_JWT_SECRET="%s"\n' "${jwt_secret}" >>"${initial_output}/app.env"
    printf 'jwt-secret,%s\n' "${jwt_secret}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

dozzle)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    hash_password_bcrypt "${matej_password}" >"${tmpdir}/matej-password-encrypted.txt"
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    hash_password_bcrypt "${homelab_test_password}" >"${tmpdir}/homelab-test-password-encrypted.txt"

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    printf 'users:\n' >>"${initial_output}/dozzle-users.yml"
    printf '    matej:\n' >>"${initial_output}/dozzle-users.yml"
    printf '        email: matej@matejhome.com\n' >>"${initial_output}/dozzle-users.yml"
    printf '        name: matej\n' >>"${initial_output}/dozzle-users.yml"
    printf '        password: %s\n' "$(cat "${tmpdir}/matej-password-encrypted.txt")" >>"${initial_output}/dozzle-users.yml"
    printf '    homelab-test:\n' >>"${initial_output}/dozzle-users.yml"
    printf '        email: homelab-test@matejhome.com\n' >>"${initial_output}/dozzle-users.yml"
    printf '        name: homelab-test\n' >>"${initial_output}/dozzle-users.yml"
    printf '        password: %s\n' "$(cat "${tmpdir}/homelab-test-password-encrypted.txt")" >>"${initial_output}/dozzle-users.yml"

    # Dozzle-agent #
    mkdir -p "${initial_output}/certs/dozzle"
    load_secret ".${app_full_name_key}.agent.key" "dev=real" | base64 -d >"${initial_output}/certs/dozzle/key.pem"
    load_secret ".${app_full_name_key}.agent.cert" "dev=real" | base64 -d >"${initial_output}/certs/dozzle/cert.pem"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

dozzleagent)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    docker_sockguard_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"

    # App #
    mkdir -p "${initial_output}/certs/dozzle"
    openssl genpkey -algorithm RSA -out "${tmpdir}/key.pem" -pkeyopt rsa_keygen_bits:4096
    openssl req -new -sha256 -key "${tmpdir}/key.pem" -out "${tmpdir}/request.csr" -subj "/C=SK/ST=Slovakia/L=Bratislava/O=Homelab"
    openssl x509 -req -sha256 -in "${tmpdir}/request.csr" -signkey "${tmpdir}/key.pem" -out "${tmpdir}/cert.pem" -days 3650
    load_secret ".dozzle.agent.key" "dev=value=$(base64 -w 0 <"${tmpdir}/key.pem")" | base64 -d >"${initial_output}/certs/dozzle/key.pem"
    load_secret ".dozzle.agent.cert" "dev=value=$(base64 -w 0 <"${tmpdir}/cert.pem")" | base64 -d >"${initial_output}/certs/dozzle/cert.pem"
    rm -f "${tmpdir}/key.pem" "${tmpdir}/request.csr" "${tmpdir}/cert.pem"

    # Docker Sockguard #
    write_http_auth_user prometheus "${docker_sockguard_prometheus_password}" docker-sockguard-prometheus
    write_http_auth_user matej "${matej_password}" docker-sockguard-prometheus
    printf 'docker-sockguard-prometheus,%s\n' "${docker_sockguard_prometheus_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

gatus)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    app_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'PASSWORD_ENCRYPTED="%s"\n' "$(hash_password_bcrypt "${matej_password}" | base64 -w 0)" >>"${initial_output}/app.env"
    write_http_auth_user matej "${matej_password}" users-viewers
    write_http_auth_user matej "${matej_password}" users-admins

    write_http_auth_user prometheus "${app_prometheus_password}" prometheus
    printf 'app-prometheus,%s\n' "${app_prometheus_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-viewer "${homelab_viewer_password}" users-viewers
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-test "${homelab_test_password}" users-viewers
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    # Main credentials
    printf 'CERTBOT__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.certbot.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_ODROID_H3__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.dockerstats_odroid_h3.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.dockerstats_odroid_h4_ultra.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GATUS_1__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.gatus_1.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GATUS_2__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.gatus_2.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GOTIFY__TOKEN="%s"\n' "$(load_secret '.gotify.app.gatus_token' dev=real)" >>"${initial_output}/app.env"
    printf 'KIWIX_WIKIPEDIA__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.kiwix_wikipedia.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'KIWIX_WIKTIONARY__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.kiwix_wiktionary.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'LIBRETRANSLATE__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.libretranslate.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'MOTIONEYE_KITCHEN__STREAM_PASSWORD="%s"\n' "$(load_secret '.motioneye_kitchen.app.stream_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_ODROID_H3__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_odroid_h3.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_ODROID_H4_ULTRA__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NTFY__TOKEN="%s"\n' "$(load_secret '.ntfy.app.homelab_publisher_token' dev=real)" >>"${initial_output}/app.env"
    printf 'OLLAMA__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.ollama.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'OLLAMA_PRIVATE__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.ollama_private.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PROMETHEUS__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.prometheus.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'SMOKEPING__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.smokeping.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'SMTP4DEV__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.smtp4dev.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'TAILSCALE__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.tailscale.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_BLACKHOLE_1__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.unbound_blackhole_1.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_DEFAULT_1__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.unbound_default_1.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_GUESTS_1__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.unbound_guests_1.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_INTERNAL_1__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.unbound_internal_1.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_IOT_1__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.unbound_iot_1.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MATEJ_1__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.unbound_matej_1.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MONIKA_1__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.unbound_monika_1.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_BLACKHOLE_2__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.unbound_blackhole_2.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_DEFAULT_2__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.unbound_default_2.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_GUESTS_2__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.unbound_guests_2.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_INTERNAL_2__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.unbound_internal_2.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_IOT_2__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.unbound_iot_2.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MATEJ_2__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.unbound_matej_2.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MONIKA_2__HOMELAB_VIEWER_PASSWORD="%s"\n' "$(load_secret '.unbound_monika_2.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"

    # Other apps metrics credentials #
    printf 'DAWARICH__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dawarich.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_ODROID_H3__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_odroid_h3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_odroid_h4_ultra.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GATUS_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.gatus_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GATUS_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.gatus_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HEALTHCHECKS__PROMETHEUS_PROJECT="%s"\n' "$(load_secret '.healthchecks.app.project_id' dev=real)" >>"${initial_output}/app.env"
    printf 'HEALTHCHECKS__APP_PROMETHEUS_TOKEN="%s"\n' "$(load_secret '.healthchecks.app.api_key_readonly' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEASSISTANT__APP_PROMETHEUS_TOKEN="%s"\n' "$(load_secret '.homeassistant.app.homelab_viewer_api_key' dev=real)" >>"${initial_output}/app.env"
    printf 'JELLYFIN__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.jellyfin.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'LIBRETRANSLATE__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.libretranslate.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'MINIO__APP_PROMETHEUS_TOKEN="%s"\n' "$(load_secret '.minio.app.prometheus_token' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_ODROID_H3__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_odroid_h3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_ODROID_H4_ULTRA__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_3__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_4__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_4.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PROMETHEUS__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.prometheus.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'SAMBA_DATA__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.samba_data.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_BLACKHOLE_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_blackhole_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_DEFAULT_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_default_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_GUESTS_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_guests_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_INTERNAL_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_internal_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_IOT_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_iot_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MATEJ_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_matej_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MONIKA_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_monika_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_BLACKHOLE_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_blackhole_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_DEFAULT_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_default_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_GUESTS_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_guests_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_INTERNAL_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_internal_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_IOT_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_iot_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MATEJ_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_matej_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MONIKA_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_monika_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UPTIMEKUMA_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.uptimekuma_1.app.api_key' dev=real)" >>"${initial_output}/app.env"
    printf 'UPTIMEKUMA_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.uptimekuma_2.app.api_key' dev=real)" >>"${initial_output}/app.env"
    printf 'VIKUNJA__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.vikunja.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'TAILSCALE__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.tailscale.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"

    # Docker Sockguard #
    printf 'DOCKERSTATS_ODROID_H3__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_odroid_h3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_odroid_h4_ultra.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_ODROID_H3__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_odroid_h3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_ODROID_H4_ULTRA__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_odroid_h4_ultra.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_2G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_2g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_4G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NTFY__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.ntfy.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_1__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_2__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_3__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_4__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_4.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'RENOVATEBOT__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.renovatebot.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"

    # Redis metrics credentials #
    printf 'DAWARICH__REDIS_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dawarich.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERCACHE_DOCKERHUB__REDIS_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockercache_dockerhub.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GITCACHE_GITHUB__REDIS_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.gitcache_github.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NPMCACHE__REDIS_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.npmcache.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"

    # RunWisp metrics credentials #
    printf 'RENOVATEBOT__RUNWISP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret ".renovatebot.metrics.prometheus_user" dev=real)" >>"${initial_output}/app.env"

    # Other apps proxy metrics credentials #
    printf 'ACTUALBUDGET__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.actualbudget.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'ADVENTURELOG__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.adventurelog.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'BENTOPDF__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.bentopdf.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CERTBOT__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.certbot.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_DOCKERSTATS__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_dockerstats.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_DOZZLEAGENT__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_dozzleagent.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_GATUS__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_gatus.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_KIWIX__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_kiwix.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_NODEEXPORTER__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_nodeexporter.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_PIHOLE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_pihole.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_UNBOUND__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_unbound.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_UPTIMEKUMA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_uptimekuma.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_VNC__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_vnc.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CHANGEDETECTION__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.changedetection.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DAWARICH__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dawarich.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERCACHE_DOCKERHUB__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockercache_dockerhub.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_ODROID_H3__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_odroid_h3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_odroid_h4_ultra.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_ODROID_H3__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_odroid_h3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_ODROID_H4_ULTRA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_odroid_h4_ultra.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_2G__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_2g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DONETICK__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.donetick.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzle.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GATUS_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.gatus_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GATUS_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.gatus_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GITCACHE_GITHUB__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.gitcache_github.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GOTIFY__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.gotify.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GRAFANA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.grafana.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HEALTHCHECKS__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.healthchecks.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEASSISTANT__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.homeassistant.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.homepage.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'JELLYFIN__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.jellyfin.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'KIWIX_WIKIPEDIA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.kiwix_wikipedia.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'KIWIX_WIKTIONARY__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.kiwix_wiktionary.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'KOFFAN__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.koffan.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'LIBRETRANSLATE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.libretranslate.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'MINIO__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.minio.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'MINIO_CONSOLE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.minio.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'MOTIONEYE_KITCHEN__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.motioneye_kitchen.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NETALERTX__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.netalertx.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_ODROID_H3__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_odroid_h3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_ODROID_H4_ULTRA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NPMCACHE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.npmcache.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NTFY__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.ntfy.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'OLLAMA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.ollama.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'OLLAMA_PRIVATE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.ollama_private.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'OMADACONTROLLER__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.omadacontroller.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'OPENSPEEDTEST__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.openspeedtest.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'OPENWEBUI__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.openwebui.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'OPENWEBUI_PRIVATE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.openwebui_private.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_3__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_4__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_4.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PLANKA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.planka.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PREBUDGET__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.grafana.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PROMETHEUS__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.prometheus.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'RENOVATEBOT__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.renovatebot.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'REPORTPORTAL__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.reportportal.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'SAMBA_DATA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.samba_data.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'SMOKEPING__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.smokeping.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'SMTP4DEV__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.smtp4dev.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'SPEEDTESTTRACKER__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.speedtesttracker.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'TAILSCALE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.tailscale.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'TVHEADEND__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.tvheadend.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_BLACKHOLE_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_blackhole_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_DEFAULT_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_default_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_GUESTS_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_guests_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_INTERNAL_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_internal_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_IOT_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_iot_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MATEJ_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_matej_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MONIKA_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_monika_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_BLACKHOLE_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_blackhole_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_DEFAULT_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_default_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_GUESTS_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_guests_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_INTERNAL_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_internal_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_IOT_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_iot_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MATEJ_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_matej_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MONIKA_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_monika_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNIFICONTROLLER__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unificontroller.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UPTIMEKUMA_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.uptimekuma_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UPTIMEKUMA_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.uptimekuma_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'VAULTWARDEN__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.vaultwarden.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'VIKUNJA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.vikunja.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'VNC_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.vnc_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

gitcache)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    postgres_password="$(load_secret ".${app_full_name_key}.postgres.user" dev=default)"
    redis_password="$(load_secret ".${app_full_name_key}.redis.user" dev=default)"
    redis_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"
    redis_exporter_password="$(load_secret ".${app_full_name_key}.redis.exporter_user" dev=default)"

    # App #
    printf 'PGPASSWORD="%s"\n' "${postgres_password}" >>"${initial_output}/app.env"

    # Postgres #
    printf 'POSTGRES_PASSWORD="%s"\n' "${postgres_password}" >>"${initial_output}/postgres.env"

    # Redis #
    printf 'REDIS_PASSWORD="%s"\n' "${redis_password}" >>"${initial_output}/redis.env"
    printf 'REDIS_EXPORTER_PASSWORD="%s"\n' "${redis_exporter_password}" >>"${initial_output}/redis.env"
    printf 'REDIS_PASSWORD="%s"\n' "${redis_exporter_password}" >>"${initial_output}/redis-prometheus-exporter.env"
    write_http_auth_user prometheus "${redis_prometheus_password}" redis-prometheus
    write_http_auth_user matej "${matej_password}" redis-prometheus
    printf 'redis-prometheus,%s\n' "${redis_prometheus_password}" >>"${initial_output}/.secrets.csv"
    printf 'REDIS_PASSWORD="%s"\n' "${redis_password}" >>"${initial_output}/app.env"
    printf 'redis,%s\n' "${redis_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

gotify)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'GOTIFY_DEFAULTUSER_PASS="%s"\n' "${matej_password}" >>"${initial_output}/app.env"
    printf 'GOTIFY_DEFAULTUSER_PASS="%s"\n' "${matej_password}" >>"${initial_output}/app-setup.env"
    printf 'USER_MATEJ_PASSWORD="%s"\n' "${matej_password}" >>"${initial_output}/app-setup.env"

    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"
    printf 'USER_HOMELAB_TEST_PASSWORD="%s"\n' "${homelab_test_password}" >>"${initial_output}/app-setup.env"

    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"
    printf 'USER_HOMELAB_VIEWER_PASSWORD="%s"\n' "${homelab_viewer_password}" >>"${initial_output}/app-setup.env"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

grafana)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'GF_SECURITY_ADMIN_PASSWORD="%s"\n' "${matej_password}" >>"${initial_output}/app.env"

    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"

    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

healthchecks)
    # Preload #
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    secret_key="$(load_secret ".${app_full_name_key}.app.secret_key" dev=default)"
    api_key_readonly="$(load_secret '.healthchecks.app.api_key_readonly' dev=empty)"
    api_key_readwrite="$(load_secret '.healthchecks.app.api_key_readwrite' dev=empty)"
    ping_key="$(load_secret '.healthchecks.app.ping_key' dev=empty)"
    project_id="$(load_secret '.healthchecks.app.project_id' dev=empty)"

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"
    printf 'SECRET_KEY="%s"\n' "${secret_key}" >>"${initial_output}/app.env"
    printf 'api-key-readonly,%s\n' "${api_key_readonly}" >>"${initial_output}/.secrets.csv"
    printf 'api-key-readwrite,%s\n' "${api_key_readwrite}" >>"${initial_output}/.secrets.csv"
    printf 'ping-key,%s\n' "${ping_key}" >>"${initial_output}/.secrets.csv"
    printf 'project-id,%s\n' "${project_id}" >>"${initial_output}/.secrets.csv"

    # App setup #
    printf 'HEALTHCHECKS_API_KEY="%s"\n' "${api_key_readwrite}" >>"${initial_output}/app-setup.env"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

homeassistant)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    monika_password="$(load_secret ".${app_full_name_key}.app.monika_user" dev=default)"
    homelab_admin_password="$(load_secret ".${app_full_name_key}.app.homelab_admin_user" dev=default)"
    write_http_auth_user homelab-admin "${homelab_admin_password}" prometheus
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    homelab_admin_api_key="$(load_secret ".${app_full_name_key}.app.homelab_admin_api_key" dev=empty)"
    homelab_viewer_api_key="$(load_secret ".${app_full_name_key}.app.homelab_viewer_api_key" dev=empty)"

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'monika,%s\n' "${monika_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-admin,%s\n' "${homelab_admin_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-admin-api-key,%s\n' "${homelab_admin_api_key}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-viewer-api-key,%s\n' "${homelab_viewer_api_key}" >>"${initial_output}/.secrets.csv"

    # App setup #
    printf 'USER_MATEJ_PASSWORD="%s"\n' "${matej_password}" >>"${initial_output}/app-setup.env"
    printf 'USER_MONIKA_PASSWORD="%s"\n' "${monika_password}" >>"${initial_output}/app-setup.env"
    printf 'USER_HOMELAB_ADMIN_PASSWORD="%s"\n' "${homelab_admin_password}" >>"${initial_output}/app-setup.env"
    printf 'USER_HOMELAB_VIEWER_PASSWORD="%s"\n' "${homelab_viewer_password}" >>"${initial_output}/app-setup.env"
    printf 'USER_HOMELAB_TEST_PASSWORD="%s"\n' "${homelab_test_password}" >>"${initial_output}/app-setup.env"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

homepage)
    # Preload #
    admin_password="$(load_secret ".${app_full_name_key}.app.admin_user" dev=default)"
    secret_key="$(load_secret ".${app_full_name_key}.app.secret_key" "dev=value=$(openssl rand -base64 32)")"

    # App #
    printf 'HOMEPAGE_AUTH_PASSWORD="%s"\n' "${admin_password}" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_AUTH_SECRET="%s"\n' "${secret_key}" >>"${initial_output}/app.env"

    # Other services #
    printf 'HOMEPAGE_VAR__CHANGEDETECTION__APIKEY="%s"\n' "$(load_secret '.changedetection.app.api_key' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__GATUS_1__PASSWORD="%s"\n' "$(load_secret '.gatus_1.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__GATUS_2__PASSWORD="%s"\n' "$(load_secret '.gatus_2.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__GRAFANA__PASSWORD="%s"\n' "$(load_secret '.grafana.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__HEALTHCHECKS__APIKEY="%s"\n' "$(load_secret '.healthchecks.app.api_key_readonly' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__HOMEASSISTANT__APIKEY="%s"\n' "$(load_secret '.homeassistant.app.homelab_admin_api_key' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__JELLYFIN__APIKEY="%s"\n' "$(load_secret '.jellyfin.app.api_key' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__MOTIONEYE_KITCHEN__HOMELAB_STREAM_PASSWORD="%s"\n' "$(load_secret '.motioneye_kitchen.app.stream_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__NETALERTX__APIKEY="%s"\n' "$(load_secret '.netalertx.app.api_key' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__OMADACONTROLLER__PASSWORD="%s"\n' "$(load_secret '.omadacontroller.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__PIHOLE_1__PASSWORD="%s"\n' "$(load_secret '.pihole_1.app.admin_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__PIHOLE_2__PASSWORD="%s"\n' "$(load_secret '.pihole_2.app.admin_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__PIHOLE_3__PASSWORD="%s"\n' "$(load_secret '.pihole_3.app.admin_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__PIHOLE_4__PASSWORD="%s"\n' "$(load_secret '.pihole_4.app.admin_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__PROMETHEUS__PASSWORD="%s"\n' "$(load_secret '.prometheus.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__SPEEDTESTTRACKER__APIKEY="%s"\n' "$(load_secret '.speedtesttracker.app.api_key_readonly' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__UNIFICONTROLLER__PASSWORD="%s"\n' "$(load_secret '.unificontroller.app.homelab_viewer_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE_VAR__VIKUNJA__APIKEY="%s"\n' "$(load_secret '.vikunja.app.matej_api_key_readonly' dev=real)" >>"${initial_output}/app.env"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    printf 'FAVICON_PASSWORD="%s"\n' "${admin_password}" >>"${initial_output}/favicons.env"

    # Widgets
    printf 'KIWIX_WIKIPEDIA_PASSWORD="%s"\n' "$(load_secret '.kiwix_wikipedia.app.homelab_viewer_user' dev=real)" >>"${initial_output}/widgets.env"
    printf 'KIWIX_WIKTIONARY_PASSWORD="%s"\n' "$(load_secret '.kiwix_wiktionary.app.homelab_viewer_user' dev=real)" >>"${initial_output}/widgets.env"
    printf 'PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.prometheus.app.homelab_viewer_user' dev=real)" >>"${initial_output}/widgets.env"
    printf 'RENOVATEBOT_RUNWISP_VIEWER_API_TOKEN="%s"\n' "$(load_secret '.renovatebot.runwisp.viewer_api_token' dev=real)" >>"${initial_output}/widgets.env"
    printf 'SMTP4DEV_PASSWORD="%s"\n' "$(load_secret '.smtp4dev.app.homelab_viewer_user' dev=real)" >>"${initial_output}/widgets.env"
    ;;

jellyfin)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    monika_password="$(load_secret ".${app_full_name_key}.app.monika_user" dev=default)"
    homelab_admin_password="$(load_secret ".${app_full_name_key}.app.homelab_admin_user" dev=default)"
    write_http_auth_user homelab-admin "${homelab_admin_password}" prometheus
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'monika,%s\n' "${monika_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-admin,%s\n' "${homelab_admin_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    app_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"
    write_http_auth_user prometheus "${app_prometheus_password}" prometheus
    printf 'app-prometheus,%s\n' "${app_prometheus_password}" >>"${initial_output}/.secrets.csv"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

kiwix)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    monika_password="$(load_secret ".${app_full_name_key}.app.monika_user" dev=default)"
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    write_http_auth_user matej "${matej_password}" users-viewers
    write_http_auth_user matej "${matej_password}" users-admins
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user monika "${monika_password}" users-viewers
    write_http_auth_user monika "${monika_password}" users-admins
    printf 'monika,%s\n' "${monika_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-viewer "${homelab_viewer_password}" users-viewers
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-test "${homelab_test_password}" users-viewers
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

koffan)
    # Preload #
    admin_password="$(load_secret ".${app_full_name_key}.app.admin_user" dev=default)"

    # App #
    printf 'admin,%s\n' "${admin_password}" >>"${initial_output}/.secrets.csv"
    printf 'APP_PASSWORD="%s"\n' "${admin_password}" >>"${initial_output}/app.env"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

libretranslate)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    monika_password="$(load_secret ".${app_full_name_key}.app.monika_user" dev=default)"
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    app_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    write_http_auth_user matej "${matej_password}" users-viewers
    write_http_auth_user matej "${matej_password}" users-admins
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user monika "${monika_password}" users-viewers
    write_http_auth_user monika "${monika_password}" users-admins
    printf 'monika,%s\n' "${monika_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-viewer "${homelab_viewer_password}" users-viewers
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-test "${homelab_test_password}" users-viewers
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user prometheus "${app_prometheus_password}" prometheus
    printf 'app-prometheus,%s\n' "${app_prometheus_password}" >>"${initial_output}/.secrets.csv"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

minio)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_writer_password="$(load_secret ".${app_full_name_key}.app.homelab_writer_user" dev=default)"
    write_http_auth_user homelab-writer "${homelab_writer_password}" prometheus
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-writer,%s\n' "${homelab_writer_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"
    printf 'MINIO_ROOT_PASSWORD="%s"\n' "${matej_password}" >>"${initial_output}/app.env"

    # App setup #
    printf 'MINIO_MATEJ_PASSWORD="%s"\n' "${matej_password}" >>"${initial_output}/app-setup.env"
    printf 'MINIO_HOMELAB_WRITER_PASSWORD="%s"\n' "${homelab_writer_password}" >>"${initial_output}/app-setup.env"
    printf 'MINIO_HOMELAB_VIEWER_PASSWORD="%s"\n' "${homelab_viewer_password}" >>"${initial_output}/app-setup.env"
    printf 'MINIO_HOMELAB_TEST_PASSWORD="%s"\n' "${homelab_test_password}" >>"${initial_output}/app-setup.env"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

motioneye)
    # Preload #
    admin_password="$(load_secret ".${app_full_name_key}.app.admin_user" dev=default)"
    stream_password="$(load_secret ".${app_full_name_key}.app.stream_user" dev=default)"

    # App #
    printf 'admin,%s\n' "${admin_password}" >>"${initial_output}/.secrets.csv"
    printf 'stream,%s\n' "${stream_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

netalertx)
    # TODO: Finish NetAlertX secrets

    # Preload #
    admin_password="$(load_secret ".${app_full_name_key}.app.admin_user" dev=default)"

    # App #
    printf 'admin,%s\n' "${admin_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

nodeexporter)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    app_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    write_http_auth_user matej "${matej_password}" users-viewers
    write_http_auth_user matej "${matej_password}" users-admins
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-viewer "${homelab_viewer_password}" users-viewers
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-test "${homelab_test_password}" users-viewers
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user prometheus "${app_prometheus_password}" prometheus
    printf 'app-prometheus,%s\n' "${app_prometheus_password}" >>"${initial_output}/.secrets.csv"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

npmcache)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    redis_password="$(load_secret ".${app_full_name_key}.redis.user" dev=default)"
    redis_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"
    redis_exporter_password="$(load_secret ".${app_full_name_key}.redis.exporter_user" dev=default)"

    # Redis #
    printf 'REDIS_PASSWORD="%s"\n' "${redis_password}" >>"${initial_output}/redis.env"
    printf 'REDIS_EXPORTER_PASSWORD="%s"\n' "${redis_exporter_password}" >>"${initial_output}/redis.env"
    printf 'REDIS_PASSWORD="%s"\n' "${redis_exporter_password}" >>"${initial_output}/redis-prometheus-exporter.env"
    write_http_auth_user prometheus "${redis_prometheus_password}" redis-prometheus
    write_http_auth_user matej "${matej_password}" redis-prometheus
    printf 'redis-prometheus,%s\n' "${redis_prometheus_password}" >>"${initial_output}/.secrets.csv"
    printf 'REDIS_PASSWORD="%s"\n' "${redis_password}" >>"${initial_output}/app.env"
    printf 'redis,%s\n' "${redis_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

ntfy)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_publisher_password="$(load_secret ".${app_full_name_key}.app.homelab_publisher_user" dev=default)"
    write_http_auth_user homelab-publisher "${homelab_publisher_password}" prometheus
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    docker_sockguard_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'NTFY_PASSWORD_MATEJ="%s"\n' "${matej_password}" >>"${initial_output}/app.env"

    printf 'homelab-publisher,%s\n' "${homelab_publisher_password}" >>"${initial_output}/.secrets.csv"
    printf 'NTFY_PASSWORD_HOMELAB_PUBLISHER="%s"\n' "${homelab_publisher_password}" >>"${initial_output}/app.env"

    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"
    printf 'NTFY_PASSWORD_HOMELAB_VIEWER="%s"\n' "${homelab_viewer_password}" >>"${initial_output}/app.env"

    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"
    printf 'NTFY_PASSWORD_HOMELAB_TEST="%s"\n' "${homelab_test_password}" >>"${initial_output}/app.env"

    # Docker Sockguard #
    write_http_auth_user prometheus "${docker_sockguard_prometheus_password}" docker-sockguard-prometheus
    write_http_auth_user matej "${matej_password}" docker-sockguard-prometheus
    printf 'docker-sockguard-prometheus,%s\n' "${docker_sockguard_prometheus_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

ollama)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    openwebui_password="$(load_secret ".${app_full_name_key}.app.openwebui_user" dev=default)"

    # App #
    write_http_auth_user matej "${matej_password}" users-viewers
    write_http_auth_user matej "${matej_password}" users-admins
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-viewer "${homelab_viewer_password}" users-viewers
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-test "${homelab_test_password}" users-viewers
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user openwebui "${openwebui_password}" users-viewers
    write_http_auth_user openwebui "${openwebui_password}" users-admins
    printf 'openwebui,%s\n' "${openwebui_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

omadacontroller)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_admin_password="$(load_secret ".${app_full_name_key}.app.homelab_admin_user" dev=default)"
    write_http_auth_user homelab-admin "${homelab_admin_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-admin,%s\n' "${homelab_admin_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

openspeedtest)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

openwebui)
    suffix=''
    if printf '%s' "${app_full_name_key}" | grep --extended-regexp '[_-]private$' >'/dev/null' 2>&1; then
        suffix='_private'
    fi

    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    ollama_openwebui_password="$(load_secret ".ollama${suffix}.app.openwebui_user" dev=real)"
    secret_key="$(load_secret ".${app_full_name_key}.app.secret_key" "dev=value=$(openssl rand -hex 16)")"
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"

    # App #
    printf 'OLLAMA_BASE_URL="%s"\n' "https://openwebui:${ollama_openwebui_password}@${DOCKER_COMPOSE_OLLAMA_UPSTREAM_DOMAIN}" >>"${initial_output}/app.env"

    printf 'WEBUI_SECRET_KEY="%s"\n' "${secret_key}" >>"${initial_output}/app.env"
    printf 'secret-key,%s\n' "${secret_key}" >>"${initial_output}/.secrets.csv"
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

pihole)
    # Preload #
    admin_password="$(load_secret ".${app_full_name_key}.app.admin_user" dev=default)"
    app_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"
    docker_sockguard_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"

    # App #
    printf 'admin,%s\n' "${admin_password}" >>"${initial_output}/.secrets.csv"
    printf 'FTLCONF_webserver_api_password="%s"\n' "${admin_password}" >>"${initial_output}/app.env"

    # App prometheus exporter #
    printf 'PIHOLE_PASSWORD="%s"\n' "${admin_password}" >>"${initial_output}/app-prometheus-exporter.env"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${admin_password}" proxy-prometheus
    write_http_auth_user matej "${admin_password}" proxy-status

    write_http_auth_user prometheus "${app_prometheus_password}" prometheus
    write_http_auth_user matej "${admin_password}" prometheus
    printf 'app-prometheus,%s\n' "${app_prometheus_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user prometheus "${docker_sockguard_prometheus_password}" docker-sockguard-prometheus
    write_http_auth_user matej "${admin_password}" docker-sockguard-prometheus
    printf 'docker-sockguard-prometheus,%s\n' "${docker_sockguard_prometheus_password}" >>"${initial_output}/.secrets.csv"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

planka)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    matej_email='matej@matejhome.com'
    secret_key="$(load_secret ".${app_full_name_key}.app.secret_key" "dev=value=$(openssl rand -hex 64)")"
    postgres_password="$(load_secret ".${app_full_name_key}.postgres.user" dev=default)"

    # App #
    printf 'SECRET_KEY="%s"\n' "${secret_key}" >>"${initial_output}/app.env"
    printf 'secret-key,%s\n' "${secret_key}" >>"${initial_output}/.secrets.csv"

    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'DEFAULT_ADMIN_PASSWORD="%s"\n' "${matej_password}" >>"${initial_output}/app.env"
    printf 'DEFAULT_ADMIN_EMAIL="%s"\n' "${matej_email}" >>"${initial_output}/app.env"
    printf 'DEFAULT_ADMIN_USERNAME="%s"\n' "$(printf '%s' "${matej_email}" | cut -d '@' -f 1)" >>"${initial_output}/app.env"
    printf 'DEFAULT_ADMIN_NAME="%s"\n' "$(printf '%s' "${matej_email}" | cut -d '@' -f 1 | awk '{print toupper(substr($0, 1, 1)) substr($0, 2)}')" >>"${initial_output}/app.env"

    # Postgres #
    printf 'DATABASE_PASSWORD="%s"\n' "${postgres_password}" >>"${initial_output}/app.env"
    printf 'POSTGRES_PASSWORD="%s"\n' "${postgres_password}" >>"${initial_output}/postgres.env"
    printf 'postgres,%s\n' "${postgres_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

prebudget)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'PASSWORD_ENCRYPTED="%s"\n' "${matej_password}" >>"${initial_output}/app.env"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

prometheus)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'PROMETHEUS__MATEJ_PASSWORD_ENCRYPTED="%s"\n' "$(hash_password_bcrypt "${matej_password}" | base64 -w 0)" >>"${initial_output}/app.env"
    write_http_auth_user matej "${matej_password}" users-viewers
    write_http_auth_user matej "${matej_password}" users-admins

    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"
    printf 'PROMETHEUS__HOMELAB_VIEWER_PASSWORD_ENCRYPTED="%s"\n' "$(hash_password_bcrypt "${homelab_viewer_password}" | base64 -w 0)" >>"${initial_output}/app.env"
    printf 'PROMETHEUS__HOMELAB_VIEWER_PASSWORD="%s"\n' "${homelab_viewer_password}" >>"${initial_output}/app.env"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" users-viewers

    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"
    printf 'PROMETHEUS__HOMELAB_TEST_PASSWORD_ENCRYPTED="%s"\n' "$(hash_password_bcrypt "${homelab_test_password}" | base64 -w 0)" >>"${initial_output}/app.env"
    write_http_auth_user homelab-test "${homelab_test_password}" users-viewers

    printf 'app-prometheus,%s\n' "${prometheus_password}" >>"${initial_output}/.secrets.csv"
    printf 'PROMETHEUS__PROMETHEUS_PASSWORD_ENCRYPTED="%s"\n' "$(hash_password_bcrypt "${prometheus_password}" | base64 -w 0)" >>"${initial_output}/app.env"
    write_http_auth_user prometheus "${prometheus_password}" prometheus

    # Other apps metrics credentials #
    printf 'DAWARICH__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dawarich.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_ODROID_H3__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_odroid_h3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_odroid_h4_ultra.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GATUS_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.gatus_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GATUS_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.gatus_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HEALTHCHECKS__PROMETHEUS_PROJECT="%s"\n' "$(load_secret '.healthchecks.app.project_id' dev=real)" >>"${initial_output}/app.env"
    printf 'HEALTHCHECKS__APP_PROMETHEUS_TOKEN="%s"\n' "$(load_secret '.healthchecks.app.api_key_readonly' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEASSISTANT__APP_PROMETHEUS_TOKEN="%s"\n' "$(load_secret '.homeassistant.app.homelab_viewer_api_key' dev=real)" >>"${initial_output}/app.env"
    printf 'JELLYFIN__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.jellyfin.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'LIBRETRANSLATE__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.libretranslate.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'MINIO__APP_PROMETHEUS_TOKEN="%s"\n' "$(load_secret '.minio.app.prometheus_token' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_ODROID_H3__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_odroid_h3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_ODROID_H4_ULTRA__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_3__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_4__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_4.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PROMETHEUS__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.prometheus.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'SAMBA_DATA__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.samba_data.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_BLACKHOLE_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_blackhole_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_DEFAULT_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_default_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_GUESTS_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_guests_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_INTERNAL_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_internal_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_IOT_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_iot_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MATEJ_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_matej_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MONIKA_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_monika_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_BLACKHOLE_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_blackhole_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_DEFAULT_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_default_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_GUESTS_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_guests_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_INTERNAL_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_internal_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_IOT_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_iot_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MATEJ_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_matej_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MONIKA_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_monika_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UPTIMEKUMA_1__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.uptimekuma_1.app.api_key' dev=real)" >>"${initial_output}/app.env"
    printf 'UPTIMEKUMA_2__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.uptimekuma_2.app.api_key' dev=real)" >>"${initial_output}/app.env"
    printf 'VIKUNJA__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.vikunja.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'TAILSCALE__APP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.tailscale.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"

    # Docker Sockguard #
    printf 'DOCKERSTATS_ODROID_H3__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_odroid_h3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_odroid_h4_ultra.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_ODROID_H3__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_odroid_h3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_ODROID_H4_ULTRA__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_odroid_h4_ultra.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_2G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_2g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_4G__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NTFY__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.ntfy.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_1__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_2__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_3__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_4__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_4.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'RENOVATEBOT__DOCKER_SOCKGUARD_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.renovatebot.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"

    # Redis metrics credentials #
    printf 'DAWARICH__REDIS_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dawarich.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERCACHE_DOCKERHUB__REDIS_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockercache_dockerhub.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GITCACHE_GITHUB__REDIS_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.gitcache_github.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NPMCACHE__REDIS_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.npmcache.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"

    # RunWisp metrics credentials #
    printf 'RENOVATEBOT__RUNWISP_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret ".renovatebot.metrics.prometheus_user" dev=real)" >>"${initial_output}/app.env"

    # Other apps proxy metrics credentials #
    printf 'ACTUALBUDGET__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.actualbudget.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'ADVENTURELOG__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.adventurelog.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'BENTOPDF__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.bentopdf.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CERTBOT__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.certbot.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_DOCKERSTATS__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_dockerstats.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_DOZZLEAGENT__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_dozzleagent.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_GATUS__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_gatus.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_KIWIX__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_kiwix.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_NODEEXPORTER__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_nodeexporter.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_PIHOLE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_pihole.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_UNBOUND__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_unbound.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_UPTIMEKUMA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_uptimekuma.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CROSSROAD_VNC__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.crossroad_vnc.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'CHANGEDETECTION__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.changedetection.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DAWARICH__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dawarich.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERCACHE_DOCKERHUB__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockercache_dockerhub.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_ODROID_H3__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_odroid_h3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_ODROID_H4_ULTRA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_odroid_h4_ultra.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_2G__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_raspberry_pi_4b_2g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOCKERSTATS_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dockerstats_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_ODROID_H3__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_odroid_h3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_ODROID_H4_ULTRA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_odroid_h4_ultra.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_2G__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_2g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLEAGENT_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzleagent_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DONETICK__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.donetick.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'DOZZLE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.dozzle.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GATUS_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.gatus_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GATUS_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.gatus_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GITCACHE_GITHUB__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.gitcache_github.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GOTIFY__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.gotify.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'GRAFANA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.grafana.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HEALTHCHECKS__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.healthchecks.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEASSISTANT__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.homeassistant.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'HOMEPAGE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.homepage.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'JELLYFIN__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.jellyfin.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'KIWIX_WIKIPEDIA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.kiwix_wikipedia.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'KIWIX_WIKTIONARY__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.kiwix_wiktionary.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'KOFFAN__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.koffan.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'LIBRETRANSLATE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.libretranslate.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'MINIO__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.minio.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'MINIO_CONSOLE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.minio.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'MOTIONEYE_KITCHEN__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.motioneye_kitchen.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NETALERTX__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.netalertx.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_ODROID_H3__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_odroid_h3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_ODROID_H4_ULTRA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_odroid_h4_ultra.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_2G__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_2g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NODEEXPORTER_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.nodeexporter_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NPMCACHE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.npmcache.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'NTFY__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.ntfy.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'OLLAMA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.ollama.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'OLLAMA_PRIVATE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.ollama_private.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'OMADACONTROLLER__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.omadacontroller.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'OPENSPEEDTEST__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.openspeedtest.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'OPENWEBUI__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.openwebui.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'OPENWEBUI_PRIVATE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.openwebui_private.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_3__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_3.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PIHOLE_4__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.pihole_4.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PLANKA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.planka.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PREBUDGET__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.prebudget.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'PROMETHEUS__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.prometheus.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'RENOVATEBOT__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.renovatebot.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'REPORTPORTAL__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.reportportal.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'SAMBA_DATA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.samba_data.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'SMOKEPING__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.smokeping.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'SMTP4DEV__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.smtp4dev.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'SPEEDTESTTRACKER__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.speedtesttracker.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'TAILSCALE__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.tailscale.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'TVHEADEND__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.tvheadend.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_BLACKHOLE_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_blackhole_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_DEFAULT_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_default_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_GUESTS_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_guests_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_INTERNAL_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_internal_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_IOT_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_iot_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MATEJ_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_matej_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MONIKA_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_monika_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_BLACKHOLE_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_blackhole_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_DEFAULT_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_default_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_GUESTS_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_guests_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_INTERNAL_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_internal_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_IOT_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_iot_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MATEJ_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_matej_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNBOUND_MONIKA_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unbound_monika_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UNIFICONTROLLER__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.unificontroller.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UPTIMEKUMA_1__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.uptimekuma_1.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'UPTIMEKUMA_2__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.uptimekuma_2.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'VAULTWARDEN__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.vaultwarden.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'VIKUNJA__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.vikunja.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"
    printf 'VNC_RASPBERRY_PI_4B_4G__PROXY_PROMETHEUS_PASSWORD="%s"\n' "$(load_secret '.vnc_raspberry_pi_4b_4g.metrics.prometheus_user' dev=real)" >>"${initial_output}/app.env"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    printf 'FAVICON_PASSWORD=%s\n' "${homelab_viewer_password}" >>"${initial_output}/favicons.env"
    ;;

renovatebot)
    # Preload #
    renovate_token="$(load_secret ".${app_full_name_key}.app.renovate_token" dev=real)" # PAT specific for each git host
    github_token="$(load_secret ".${app_full_name_key}.app.github_token" dev=real)"     # GitHub PAT (even if using other git hosts)
    runwisp_admin_password="$(load_secret ".${app_full_name_key}.runwisp.admin_user" dev=default)"
    write_http_auth_user matej "${runwisp_admin_password}" prometheus
    runwisp_viewer_password="$(load_secret ".${app_full_name_key}.runwisp.viewer_user" dev=default)"
    if [ "${mode}" = 'dev' ]; then
        runwisp_viewer_password="${runwisp_viewer_password}!"
    fi
    runwisp_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"
    docker_sockguard_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"
    runwisp_api_token="$(load_secret ".${app_full_name_key}.runwisp.api_token" dev=default)"
    runwisp_viewer_api_token="$(load_secret ".${app_full_name_key}.runwisp.viewer_api_token" dev=default)"

    # App #
    write_healthcheck_url "${app_full_name_machine}" app
    printf 'RENOVATE_TOKEN="%s"\n' "${renovate_token}" >>"${initial_output}/app.env"
    printf 'renovate-token,%s\n' "${renovate_token}" >>"${initial_output}/.secrets.csv"
    printf 'RENOVATE_GITHUB_COM_TOKEN="%s"\n' "${github_token}" >>"${initial_output}/app.env"
    printf 'github-token,%s\n' "${github_token}" >>"${initial_output}/.secrets.csv"

    # RunWisp #
    printf 'RUNWISP_PASSWORD="%s"\n' "${runwisp_admin_password}" >>"${initial_output}/runwisp.env"
    printf 'runwisp-admin,%s\n' "${runwisp_admin_password}" >>"${initial_output}/.secrets.csv"
    printf 'RUNWISP_VIEWER_PASSWORD="%s"\n' "${runwisp_viewer_password}" >>"${initial_output}/runwisp.env"
    printf 'runwisp-viewer,%s\n' "${runwisp_viewer_password}" >>"${initial_output}/.secrets.csv"
    printf 'RUNWISP_API_TOKEN="%s"\n' "${runwisp_api_token}" >>"${initial_output}/runwisp.env"
    printf 'runwisp-api-token,%s\n' "${runwisp_api_token}" >>"${initial_output}/.secrets.csv"
    printf 'RUNWISP_VIEWER_API_TOKEN="%s"\n' "${runwisp_viewer_api_token}" >>"${initial_output}/runwisp.env"
    printf 'runwisp-viewer-api-token,%s\n' "${runwisp_viewer_api_token}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user prometheus "${docker_sockguard_prometheus_password}" docker-sockguard-prometheus
    write_http_auth_user matej "${runwisp_admin_password}" docker-sockguard-prometheus
    printf 'docker-sockguard-prometheus,%s\n' "${docker_sockguard_prometheus_password}" >>"${initial_output}/.secrets.csv"
    write_http_auth_user prometheus "${runwisp_prometheus_password}" runwisp-prometheus
    write_http_auth_user matej "${runwisp_admin_password}" runwisp-prometheus
    printf 'runwisp-prometheus,%s\n' "${runwisp_prometheus_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${runwisp_admin_password}" proxy-prometheus
    write_http_auth_user matej "${runwisp_admin_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

reportportal)
    # Preload #
    admin_password="$(load_secret ".${app_full_name_key}.app.admin_user" dev=default)"
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    postgres_password="$(load_secret ".${app_full_name_key}.postgres.user" dev=default)"
    rabbitmq_password="$(load_secret ".${app_full_name_key}.rabbitmq.user" dev=default)"

    # App #
    printf 'admin,%s\n' "${admin_password}" >>"${initial_output}/.secrets.csv"
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"
    printf 'RP_INITIAL_ADMIN_PASSWORD="%s"\n' "${admin_password}" >>"${initial_output}/app-api.env"
    printf 'RP_DB_PASS="%s"\n' "${postgres_password}" >>"${initial_output}/app-api.env"
    printf 'RP_AMQP_PASS="%s"\n' "${rabbitmq_password}" >>"${initial_output}/app-api.env"
    printf 'RP_AMQP_APIPASS="%s"\n' "${rabbitmq_password}" >>"${initial_output}/app-api.env"
    printf 'RP_DB_PASS="%s"\n' "${postgres_password}" >>"${initial_output}/app-jobs.env"
    printf 'RP_AMQP_PASS="%s"\n' "${rabbitmq_password}" >>"${initial_output}/app-jobs.env"
    printf 'RP_AMQP_APIPASS="%s"\n' "${rabbitmq_password}" >>"${initial_output}/app-jobs.env"
    printf 'POSTGRES_PASSWORD="%s"\n' "${postgres_password}" >>"${initial_output}/app-migrations.env"
    printf 'AMQP_URL="%s%s%s%s"\n' 'amqp://' 'rabbitmq:' "${rabbitmq_password}" '@rabbitmq:5672' >>"${initial_output}/app-analyzer.env"

    # Postgres #
    printf 'postgres,%s\n' "${postgres_password}" >>"${initial_output}/.secrets.csv"
    printf 'POSTGRES_PASSWORD="%s"\n' "${postgres_password}" >>"${initial_output}/postgres.env"

    # RabbitMQ
    printf 'rabbitmq,%s\n' "${rabbitmq_password}" >>"${initial_output}/.secrets.csv"
    printf 'RABBITMQ_DEFAULT_PASS="%s"\n' "${rabbitmq_password}" >>"${initial_output}/rabbitmq.env"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

samba)
    # Preload #
    smb_password="$(load_secret ".${app_full_name_key}.app.user" dev=default)"
    app_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"

    # App #
    printf 'admin,%s\n' "${smb_password}" >>"${initial_output}/.secrets.csv"
    printf 'SAMBA_PASSWORD="%s"\n' "${smb_password}" >>"${initial_output}/app.env"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"

    write_http_auth_user prometheus "${app_prometheus_password}" prometheus
    printf 'app-prometheus,%s\n' "${app_prometheus_password}" >>"${initial_output}/.secrets.csv"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

smokeping)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    write_http_auth_user matej "${matej_password}" users-viewers
    write_http_auth_user matej "${matej_password}" users-admins
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-viewer "${homelab_viewer_password}" users-viewers
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-test "${homelab_test_password}" users-viewers
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

smtp4dev)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"

    # App #
    printf 'ServerOptions__Users__0__Password="%s"\n' "${matej_password}" >>"${initial_output}/app.env"
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"

    printf 'ServerOptions__Users__1__Password="%s"\n' "${homelab_viewer_password}" >>"${initial_output}/app.env"
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"

    printf 'ServerOptions__Users__2__Password="%s"\n' "${homelab_test_password}" >>"${initial_output}/app.env"
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    printf 'FAVICON_PASSWORD="%s"\n' "${homelab_viewer_password}" >>"${initial_output}/favicons.env"
    ;;

speedtesttracker)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    speedtest_run_token="$(load_secret ".${app_full_name_key}.app.api_key_writeonly" dev=empty)"
    speedtest_read_token="$(load_secret ".${app_full_name_key}.app.api_key_readonly" dev=empty)"
    matej_email='matej@matejhome.com'
    app_key="$(load_secret ".${app_full_name_key}.app.app_key" "dev=value=$(printf 'base64:' && openssl rand -base64 32)")"

    # App #
    write_healthcheck_url "${app_full_name_machine}" app
    printf 'matej-email,%s\n' "${matej_email}" >>"${initial_output}/.secrets.csv"
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'APP_KEY="%s"\n' "${app_key}" >>"${initial_output}/app.env"
    printf 'ADMIN_NAME="Matej"\n' >>"${initial_output}/app.env"
    printf 'ADMIN_EMAIL="%s"\n' "${matej_email}" >>"${initial_output}/app.env"
    printf 'ADMIN_PASSWORD="%s"\n' "${matej_password}" >>"${initial_output}/app.env"
    printf 'MAIL_PASSWORD=""\n' >>"${initial_output}/app.env"
    printf 'MAIL_USERNAME=""\n' >>"${initial_output}/app.env"

    # App setup #
    printf 'SPEEDTEST_RUN_TOKEN="%s"\n' "${speedtest_run_token}" >>"${initial_output}/app-setup.env"
    printf 'api-token-writeonly,%s\n' "${speedtest_run_token}" >>"${initial_output}/.secrets.csv"
    printf 'api-token-readonly,%s\n' "${speedtest_read_token}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

tailscale)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    app_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"

    auth_key_dev="$(load_secret ".${app_full_name_key}.app.auth_key_dev" dev=real)"
    auth_key="$(load_secret ".${app_full_name_key}.app.auth_key" dev=value="${auth_key_dev}")"

    # App #
    printf '%s' "${auth_key}" >"${initial_output}/auth-key.txt"
    printf 'auth-key,%s\n' "${auth_key}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    write_http_auth_user matej "${matej_password}" users-viewers
    write_http_auth_user matej "${matej_password}" users-admins
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-viewer "${homelab_viewer_password}" users-viewers
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-test "${homelab_test_password}" users-viewers
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user prometheus "${app_prometheus_password}" prometheus
    printf 'app-prometheus,%s\n' "${app_prometheus_password}" >>"${initial_output}/.secrets.csv"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

tvheadend)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    stream_password="$(load_secret ".${app_full_name_key}.app.stream_user" dev=default)"
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'stream,%s\n' "${stream_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

unbound | unbound-blackhole)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    app_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    write_http_auth_user matej "${matej_password}" users-viewers
    write_http_auth_user matej "${matej_password}" users-admins
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-viewer "${homelab_viewer_password}" users-viewers
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user homelab-test "${homelab_test_password}" users-viewers
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    write_http_auth_user prometheus "${app_prometheus_password}" prometheus
    printf 'app-prometheus,%s\n' "${app_prometheus_password}" >>"${initial_output}/.secrets.csv"

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

unificontroller)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_admin_password="$(load_secret ".${app_full_name_key}.app.homelab_admin_user" dev=default)"
    write_http_auth_user homelab-admin "${homelab_admin_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    mongodb_password="$(load_secret ".${app_full_name_key}.mongodb.user" dev=default)"
    passphrase="$(load_secret ".${app_full_name_key}.mongodb.passphrase" dev=default)"

    if [ "${mode}" = 'prod' ]; then
        unifi_domain="${DOCKER_COMPOSE_NETWORK_DOMAIN:-${app_domain}}"
        unifi_ip="${DOCKER_COMPOSE_NETWORK_IP:-$(get_app_ip "${app_dir_path}")}"
    else
        unifi_domain="${DOCKER_COMPOSE_NETWORK_DOMAIN:-localhost}"
        unifi_ip="${DOCKER_COMPOSE_NETWORK_IP:-127.0.0.1}"
    fi

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-admin,%s\n' "${homelab_admin_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"
    printf 'mtls-passphrase,%s\n' "${passphrase}" >>"${initial_output}/.secrets.csv"
    printf 'MTLS_PASSPHRASE="%s"\n' "${passphrase}" >>"${initial_output}/app.env"

    # App certs
    unifi_server_dir="${initial_output}/certs/unifi-server"
    mkdir -p "${unifi_server_dir}"
    unifi_tmpdir="$(mktemp -d "${tmpdir}/unifi.XXXXXX")"
    openssl genrsa -out "${unifi_tmpdir}/ca.key" 4096
    openssl req -x509 -new -nodes -key "${unifi_tmpdir}/ca.key" -sha256 -days 3651 \
        -subj '/C=SK/ST=SK/L=Bratislava/O=Homelab/OU=Homelab/CN=Homelab' -out "${unifi_tmpdir}/ca.crt"
    openssl req -new -newkey rsa:2048 -nodes -sha256 \
        -subj "/CN=${unifi_domain}/OU=Homelab/O=Homelab/L=Bratislava/ST=SK/C=SK" \
        -keyout "${unifi_tmpdir}/server.key" -out "${unifi_tmpdir}/server.csr"
    printf '%s\n' "subjectAltName = DNS:${unifi_domain}, DNS:unifi, IP:${unifi_ip}" >"${unifi_tmpdir}/extfile.cnf"
    openssl x509 -req -in "${unifi_tmpdir}/server.csr" \
        -CA "${unifi_tmpdir}/ca.crt" -CAkey "${unifi_tmpdir}/ca.key" \
        -CAserial "${unifi_tmpdir}/ca.srl" -CAcreateserial -out "${unifi_tmpdir}/server.crt" \
        -days 3650 -sha256 -extfile "${unifi_tmpdir}/extfile.cnf"
    openssl pkcs12 -export -name unifi -in "${unifi_tmpdir}/server.crt" \
        -inkey "${unifi_tmpdir}/server.key" -certfile "${unifi_tmpdir}/ca.crt" \
        -out "${unifi_tmpdir}/keystore" -passout 'pass:aircontrolenterprise'
    load_secret ".${app_full_name_key}.app.keystore" dev=value="$(base64 -w 0 <"${unifi_tmpdir}/keystore")" | base64 -d >"${unifi_server_dir}/keystore"
    test -s "${unifi_server_dir}/keystore" || {
        printf "Failed to write keystore for unifi-controller\n"
        exit 1
    }
    rm --recursive --force "${unifi_tmpdir}"

    # MongoDB
    printf 'mongodb,%s\n' "${mongodb_password}" >>"${initial_output}/.secrets.csv"
    printf '%s' "${mongodb_password}" >>"${initial_output}/mongodb-password.txt"
    printf 'MONGO_PASSWORD="%s"\n' "${mongodb_password}" >>"${initial_output}/mongodb.env"
    printf 'MONGO_INITDB_ROOT_PASSWORD="%s"\n' "${mongodb_password}" >>"${initial_output}/mongodb.env"

    # MongoDB certs
    mongodb_server_dir="${initial_output}/certs/mongodb-server"
    mongodb_client_dir="${initial_output}/certs/mongodb-client"
    write_mtls_ca server mongodb "${mongodb_server_dir}"
    write_mtls_cert_for_server mongodb "${mongodb_server_dir}"
    cat "${mongodb_server_dir}/server.crt" "${mongodb_server_dir}/server.key" >"${mongodb_server_dir}/server.pem"
    write_mtls_ca client mongodb "${mongodb_client_dir}"
    write_mtls_cert_for_client unifi "${mongodb_client_dir}/unifi" "${mongodb_client_dir}"
    write_mtls_cert_for_client mongodb-healthcheck "${mongodb_client_dir}/healthcheck" "${mongodb_client_dir}"
    openssl pkcs12 -export -in "${mongodb_client_dir}/unifi/client.crt" -inkey "${mongodb_client_dir}/unifi/client.key" -out "${mongodb_client_dir}/unifi/client.p12" -passout "pass:${passphrase}"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

uptimekuma)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

vaultwarden)
    # Preload #
    superadmin_password="$(load_secret ".${app_full_name_key}.app.superadmin_user" dev=default)"
    superadmin_password_hashed="$(printf '%s' "${superadmin_password}" | argon2 "$(openssl rand -base64 32)" -e -id -k 65540 -t 3 -p 4 | sed 's~\$~$$~g')"
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_viewer_password="$(load_secret ".${app_full_name_key}.app.homelab_viewer_user" dev=default)"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"

    # App #
    printf 'ADMIN_TOKEN="%s"\n' "${superadmin_password_hashed}" >>"${initial_output}/app.env"
    printf 'superadmin,%s\n' "${superadmin_password}" >>"${initial_output}/.secrets.csv"
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-viewer,%s\n' "${homelab_viewer_password}" >>"${initial_output}/.secrets.csv"
    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-prometheus
    write_http_auth_user homelab-viewer "${homelab_viewer_password}" proxy-status
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

vikunja)
    # Preload #
    matej_password="$(load_secret ".${app_full_name_key}.app.matej_user" dev=default)"
    write_http_auth_user matej "${matej_password}" prometheus
    homelab_test_password="$(load_secret ".${app_full_name_key}.app.homelab_test_user" dev=default)"
    secret_key="$(load_secret ".${app_full_name_key}.app.secret_key" "dev=value=$(openssl rand -hex 32)")"
    app_prometheus_password="$(load_secret ".${app_full_name_key}.metrics.prometheus_user" dev=default)"

    # App #
    printf 'matej,%s\n' "${matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'MATEJ_PASSWORD="%s"\n' "${matej_password}" >>"${initial_output}/app.env"

    printf 'homelab-test,%s\n' "${homelab_test_password}" >>"${initial_output}/.secrets.csv"
    printf 'HOMELAB_TEST_PASSWORD="%s"\n' "${homelab_test_password}" >>"${initial_output}/app.env"

    printf 'secret-key,%s\n' "${secret_key}" >>"${initial_output}/.secrets.csv"
    printf 'VIKUNJA_SERVICE_SECRET="%s"\n' "${secret_key}" >>"${initial_output}/app.env"

    printf 'app-prometheus,%s\n' "${app_prometheus_password}" >>"${initial_output}/.secrets.csv"
    printf 'VIKUNJA_METRICS_PASSWORD="%s"\n' "${app_prometheus_password}" >>"${initial_output}/app.env"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    touch "${initial_output}/favicons.env"
    ;;

vnc)
    # Preload #
    novnc_matej_password="$(load_secret ".${app_full_name_key}.novnc.matej_user" dev=default)"
    matej_password="${novnc_matej_password}"
    write_http_auth_user matej "${novnc_matej_password}" prometheus
    wayvnc_homelab_password="$(load_secret ".${app_full_name_key}.wayvnc.homelab_user" dev=default)"

    # App #
    printf 'novnc-matej,%s\n' "${novnc_matej_password}" >>"${initial_output}/.secrets.csv"
    printf 'WEB_AUTH_PASSWORD="%s"\n' "${novnc_matej_password}" >>"${initial_output}/novnc.env"
    printf 'wayvnc-homelab,%s\n' "${wayvnc_homelab_password}" >>"${initial_output}/.secrets.csv"
    printf 'WAYVNC_PASSWORD="%s"\n' "${wayvnc_homelab_password}" >>"${initial_output}/wayvnc.env"

    # App - RSA keys #
    ssh-keygen -m pem -f "${tmpdir}/rsa_key.pem" -t rsa -N ""
    load_secret ".${app_full_name_key}.wayvnc.rsa_private_key" "dev=value=$(base64 -w 0 <"${tmpdir}/rsa_key.pem")" | base64 -d >"${initial_output}/rsa_key.pem"
    load_secret ".${app_full_name_key}.wayvnc.rsa_public_key" "dev=value=$(base64 -w 0 <"${tmpdir}/rsa_key.pem.pub")" | base64 -d >"${initial_output}/rsa_key.pem.pub"
    rm --force "${tmpdir}/rsa_key.pem" "${tmpdir}/rsa_key.pem.pub"

    # Apache #
    write_default_proxy_users "${app_full_name_key}"
    write_http_auth_user matej "${matej_password}" proxy-prometheus
    write_http_auth_user matej "${matej_password}" proxy-status

    # Certificator #
    write_certificator_users
    write_healthcheck_url "${app_full_name_machine}" certificator

    # Favicons #
    printf 'FAVICON_PASSWORD="%s"\n' "${novnc_matej_password}" >>"${initial_output}/favicons.env"
    ;;

*)
    log ERROR "$(printf 'Unknown app "%s" at "%s"' "${app_type}" "${app_dir_path}")"
    exit 1
    ;;
esac

case "${app_type}" in
dawarich | dockercache | gitcache | npmcache)
    redis_tls_dir="${initial_output}/certs/redis-server"
    write_mtls_ca server redis "${redis_tls_dir}"
    write_mtls_cert_for_server redis "${redis_tls_dir}"
    redis_client_dir="${initial_output}/certs/redis-client"
    write_mtls_ca client redis "${redis_client_dir}"
    if [ "${app_type}" = dawarich ]; then
        write_mtls_cert_for_client app-main "${redis_client_dir}/app-main" "${redis_client_dir}"
        write_mtls_cert_for_client app-sidekiq "${redis_client_dir}/app-sidekiq" "${redis_client_dir}"
    else
        write_mtls_cert_for_client app "${redis_client_dir}/app" "${redis_client_dir}"
    fi
    write_mtls_cert_for_client healthcheck "${redis_client_dir}/healthcheck" "${redis_client_dir}"
    write_mtls_cert_for_client prometheus-exporter "${redis_client_dir}/prometheus-exporter" "${redis_client_dir}"
    ;;
*)
    true
    ;;
esac

case "${app_type}" in
adventurelog | dawarich)
    write_postgres_cert postgis "${initial_output}/certs/postgres-server"
    ;;
gitcache | planka | reportportal)
    write_postgres_cert postgres "${initial_output}/certs/postgres-server"
    ;;
*)
    true
    ;;
esac

case "${app_type}" in
adventurelog | dawarich | gitcache | planka | reportportal)
    postgres_client_ca_dir="${initial_output}/certs/postgres-client"
    write_mtls_ca client postgres "${postgres_client_ca_dir}"

    case "${app_type}" in
    adventurelog)
        postgres_clients='app-backend'
        ;;
    dawarich)
        postgres_clients='app-main app-sidekiq'
        ;;
    gitcache | planka)
        postgres_clients='app'
        ;;
    reportportal)
        postgres_clients='app-api app-jobs app-migrations'
        ;;
    *)
        log ERROR "$(printf 'Unknown Postgres client for app "%s"' "${app_type}")"
        exit 1
        ;;
    esac

    for postgres_client in ${postgres_clients}; do
        postgres_client_dir="${postgres_client_ca_dir}/${postgres_client}"
        write_mtls_cert_for_client postgres "${postgres_client_dir}" "${postgres_client_ca_dir}"
        if [ "${app_type}" = reportportal ] && [ "${postgres_client}" != app-migrations ]; then
            openssl pkcs8 -topk8 -inform PEM -outform DER -nocrypt \
                -in "${postgres_client_dir}/client.key" \
                -out "${postgres_client_dir}/client.pk8"
        fi
    done
    ;;
*)
    true
    ;;
esac

case "${app_type}" in
dockerstats | dozzleagent | ntfy | pihole | renovatebot)
    mtls_server_dir='certs/docker-socket-proxy-server'
    mtls_client_ca_dir='certs/docker-socket-proxy-client'
    mtls_client_dir="${mtls_client_ca_dir}/docker-sockguard"
    write_mtls_ca server docker-socket-proxy "${initial_output}/${mtls_server_dir}"
    write_mtls_cert_for_server docker-socket-proxy "${initial_output}/${mtls_server_dir}"
    write_mtls_ca client sockguard "${initial_output}/${mtls_client_ca_dir}"
    write_mtls_cert_for_client sockguard "${initial_output}/${mtls_client_dir}" "${initial_output}/${mtls_client_ca_dir}"

    case "${app_type}" in
    dockerstats | dozzleagent)
        sockguard_client='app'
        ;;
    ntfy | pihole)
        sockguard_client='app-setup'
        ;;
    renovatebot)
        sockguard_client='runwisp'
        ;;
    *)
        log ERROR "$(printf 'Unknown SockGuard client for app "%s"' "${app_type}")"
        exit 1
        ;;
    esac
    sockguard_server_dir='certs/docker-sockguard-server'
    sockguard_client_ca_dir='certs/docker-sockguard-client'
    sockguard_client_dir="${sockguard_client_ca_dir}/${sockguard_client}"
    write_mtls_ca server docker-sockguard "${initial_output}/${sockguard_server_dir}"
    write_mtls_cert_for_server docker-sockguard "${initial_output}/${sockguard_server_dir}"
    write_mtls_ca client "${sockguard_client}" "${initial_output}/${sockguard_client_ca_dir}"
    write_mtls_cert_for_client "$(get_app_short_name_machine "${app_dir_path}")-${sockguard_client}" "${initial_output}/${sockguard_client_dir}" "${initial_output}/${sockguard_client_ca_dir}"
    ;;

*)
    true
    ;;
esac

# Lower permissions for all secret files
find "${initial_output}" -type f -exec chmod 0400 {} \;

final_output='app-secrets'
if [ -e "${final_output}" ]; then
    rm --recursive --force "${final_output}"
fi
cp -R "${initial_output}" "${final_output}"
# mkdir "${output}"
# find "${initial_output}" -mindepth 1 -maxdepth 1 -exec sh -c 'mv "${initial_output}/$(basename "${1}")" "${output}/$(basename "${1}")"' - \;

# Cleanup
rm --recursive --force "${tmpdir}"
