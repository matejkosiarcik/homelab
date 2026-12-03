# shellcheck shell=sh

saved_shell_options="${-}" # Preserve the calling entrypoint's shell options
set -euf

# Define portable datetime format
date_supports_milliseconds="$(date '+%3N')"
case "${date_supports_milliseconds}" in
[0-9][0-9][0-9]) milliseconds_format="%3N" ;;
*) milliseconds_format="000" ;;
esac
datetime_format="+%Y-%m-%dT%H:%M:%S.${milliseconds_format}Z"

log() {
    log_level="${1}"
    shift
    log_timestamp="$(date -u "${datetime_format}")"
    printf '%s\n' "${*}" | while IFS= read -r log_message; do
        printf '%s [%s]: %s\n' "${log_timestamp}" "${log_level}" "${log_message}"
    done >&2
}

# Wait for MongoDB before starting the controller
MONGO_HEALTHCHECK_PASSWORD="$(cat "${FILE__MONGO_PASS}")"
export MONGO_HEALTHCHECK_PASSWORD
log INFO 'Waiting for MongoDB'
# shellcheck disable=SC2016
if ! timeout 90s sh -c '
    until healthcheck --endpoint "${1}" >/dev/null 2>&1; do
        sleep 1
    done
' sh '{url: "mongodb://${MONGO_HOST}:${MONGO_PORT}/${MONGO_DBNAME}", username: "${MONGO_USER}", password: "${MONGO_HEALTHCHECK_PASSWORD}", mongoAuthSource: "${MONGO_AUTHSOURCE}", tlsServerCACert: "/homelab/certs/mongodb-ca.crt", tlsClientCert: "/homelab/certs/mongodb-client.crt", tlsClientKey: "/homelab/certs/mongodb-client.key"}'; then
    log ERROR 'MongoDB did not become available'
    exit 1
fi
unset MONGO_HEALTHCHECK_PASSWORD
log INFO 'MongoDB is available'

# Preserve the JVM's default trusted CAs when adding the MongoDB CA
mkdir -p '/run/mongodb-tls'
chmod 0755 '/run/mongodb-tls'
java_bin="$(readlink -f "$(command -v java)")"
cp "$(dirname "${java_bin}")/../lib/security/cacerts" '/run/mongodb-tls/truststore'
chmod 0644 '/run/mongodb-tls/truststore'
keytool -importcert -noprompt -alias homelab-mongodb -file '/homelab/certs/mongodb-ca.crt' \
    -keystore '/run/mongodb-tls/truststore' -storepass changeit
JAVA_TOOL_OPTIONS="${JAVA_TOOL_OPTIONS:-} -Djavax.net.ssl.trustStore=/run/mongodb-tls/truststore -Djavax.net.ssl.trustStorePassword=changeit -Djavax.net.ssl.keyStore=/homelab/certs/mongodb-client.p12 -Djavax.net.ssl.keyStoreType=PKCS12 -Djavax.net.ssl.keyStorePassword=${MTLS_PASSPHRASE}"
export JAVA_TOOL_OPTIONS

# Existing installations retain their MongoDB URIs in system.properties
properties_file='/config/data/system.properties'
if [ -f "${properties_file}" ]; then
    properties_tmp="$(mktemp)"
    sed -E '
        /^(db|statdb)\.mongo\.uri=/ {
            s~([?&])tls\\?=(true|false)~\1tls\\=true~g
            /[?&]tls\\?=true/! {
                /\?/ s~$~\&tls\\=true~
                /\?/! s~$~?tls\\=true~
            }
        }
    ' "${properties_file}" >"${properties_tmp}"
    if [ "$(grep -Ec '^(db|statdb)\.mongo\.uri=.*[?&]tls\\?=true([&]|$)' "${properties_tmp}")" -ne 2 ]; then
        rm -f "${properties_tmp}"
        log ERROR 'Could not enable TLS in both MongoDB URIs'
        exit 1
    fi
    cat "${properties_tmp}" >"${properties_file}"
    rm -f "${properties_tmp}"
fi

# Copy files to real "default"
mkdir -p '/defaults'
cp -R '/homelab/original/defaults/.' '/defaults'

# Install custom certificate - mostly inspered by https://community.ui.com/questions/UniFi-Controller-SSL-Certificate-installation/2e0bb632-bd9a-406f-b675-651e068de973
if [ ! -e '/config/data/custom-certificates' ]; then
    original_dir="${PWD}"
    mkdir -p '/config/data/custom-certificates'
    cd '/config/data/custom-certificates'
    # mv ../keystore "./keystore.bak.$(date +"%Y-%m-%d_%H-%M-%S")"

    # Create certificate signing request
    keytool -genkeypair -alias unifi -keyalg RSA -keysize 2048 -dname "CN=${HOMELAB_APP_EXTERNAL_DOMAIN}, OU=Homelab, O=Homelab, L=Bratislava, S=SK, C=SK" -ext "SAN=DNS:${HOMELAB_APP_EXTERNAL_DOMAIN},DNS:unifi,IP:${HOMELAB_APP_EXTERNAL_IP}" -keystore './keystore' -storepass aircontrolenterprise
    keytool -certreq -alias unifi -ext "SAN=DNS:${HOMELAB_APP_EXTERNAL_DOMAIN},DNS:unifi,IP:${HOMELAB_APP_EXTERNAL_IP}" -keystore './keystore' -storepass aircontrolenterprise -file './unifi.req'

    # Create certificate for custom CA
    openssl genrsa -out './ca.key' 4096
    openssl req -x509 -new -nodes -key './ca.key' -sha256 -days 3651 -subj "/C=SK/ST=SK/L=Bratislava/O=Homelab/OU=Homelab/CN=Homelab" -out './ca.pem'

    # Sign the CSR with our CA to create output certificate
    printf '%s\n' "subjectAltName = DNS:${HOMELAB_APP_EXTERNAL_DOMAIN}, DNS:unifi, IP:${HOMELAB_APP_EXTERNAL_IP}" >'./extfile.cnf'
    openssl x509 -req -in './unifi.req' -CA './ca.pem' -CAkey './ca.key' -CAcreateserial -out './unifi.crt' -days 3650 -sha256 -extfile './extfile.cnf'

    # Import certificates
    keytool -import -noprompt -alias ca -file './ca.pem' -keystore './keystore' -storepass aircontrolenterprise
    keytool -import -noprompt -alias unifi -file './unifi.crt' -keystore './keystore' -storepass aircontrolenterprise

    cp './keystore' '../keystore'
    cd "${original_dir}"
fi

# Restore the calling entrypoint's shell options
case "${saved_shell_options}" in *e*) ;; *) set +e ;; esac
case "${saved_shell_options}" in *u*) ;; *) set +u ;; esac
case "${saved_shell_options}" in *f*) ;; *) set +f ;; esac
unset saved_shell_options
