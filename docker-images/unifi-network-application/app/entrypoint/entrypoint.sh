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
    until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
        sleep 1
    done
' sh '{url: "mongodb://${MONGO_HOST}:${MONGO_PORT}/${MONGO_DBNAME}", username: "${MONGO_USER}", password: "${MONGO_HEALTHCHECK_PASSWORD}", mongoAuthSource: "${MONGO_AUTHSOURCE}", tlsServerCACert: "/homelab/certs/mongodb-server/ca.crt", tlsClientCert: "/homelab/certs/mongodb-client/unifi/client.crt", tlsClientKey: "/homelab/certs/mongodb-client/unifi/client.key"}'; then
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
keytool -importcert -noprompt -alias homelab-mongodb -file '/homelab/certs/mongodb-server/ca.crt' -keystore '/run/mongodb-tls/truststore' -storepass changeit
JAVA_TOOL_OPTIONS="${JAVA_TOOL_OPTIONS:-} -Djavax.net.ssl.trustStore=/run/mongodb-tls/truststore -Djavax.net.ssl.trustStorePassword=changeit -Djavax.net.ssl.keyStore=/homelab/certs/mongodb-client/unifi/client.p12 -Djavax.net.ssl.keyStoreType=PKCS12 -Djavax.net.ssl.keyStorePassword=${MTLS_PASSPHRASE}"
export JAVA_TOOL_OPTIONS

# Existing installations retain their MongoDB URIs in system.properties
properties_file='/config/data/system.properties'
if [ -f "${properties_file}" ]; then
    properties_tmp="$(mktemp)"
    sed --regexp-extended '
        /^(db|statdb)\.mongo\.uri=/ {
            s~([?&])tls\\?=(true|false)~\1tls\\=true~g
            /[?&]tls\\?=true/! {
                /\?/ s~$~\&tls\\=true~
                /\?/! s~$~?tls\\=true~
            }
        }
    ' "${properties_file}" >"${properties_tmp}"
    if [ "$(grep --extended-regexp --count '^(db|statdb)\.mongo\.uri=.*[?&]tls\\?=true([&]|$)' "${properties_tmp}")" -ne 2 ]; then
        rm -f "${properties_tmp}"
        log ERROR 'Could not enable TLS in both MongoDB URIs'
        exit 1
    fi
    cat "${properties_tmp}" >"${properties_file}"
    rm -f "${properties_tmp}"
fi

# Copy files to real "defaults"
mkdir -p '/defaults'
cp -R '/homelab/original/defaults/.' '/defaults'

# Install the generated UniFi keystore
mkdir -p '/config/data'
cp '/homelab/certs/unifi-server/keystore' '/config/data/keystore'
chmod 0644 '/config/data/keystore'

log INFO 'Starting UniFi Network Application'
exec '/init'
