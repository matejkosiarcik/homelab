#!/bin/sh
set -eu
umask 077
tmpdir="$(mktemp -d)"
trap 'rm -rf "${tmpdir}"' EXIT
cd "${tmpdir}"

run_openssl() {
    if openssl "$@" >"${tmpdir}/openssl.log" 2>&1; then
        return 0
    else
        cat "${tmpdir}/openssl.log" >&2
        return 1
    fi
}

# The agents act as TLS servers and PruneMate acts as the client
run_openssl req -x509 -newkey rsa:4096 -nodes -sha256 -days 3650 \
    -subj '/CN=PruneMate agent server CA' \
    -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
    -addext 'keyUsage=critical,keyCertSign,cRLSign' \
    -keyout "${tmpdir}/server_ca.key" -out "${tmpdir}/server_ca.pem"
run_openssl req -x509 -newkey rsa:4096 -nodes -sha256 -days 3650 \
    -subj '/CN=PruneMate client CA' \
    -addext 'basicConstraints=critical,CA:TRUE,pathlen:0' \
    -addext 'keyUsage=critical,keyCertSign,cRLSign' \
    -keyout "${tmpdir}/client_ca.key" -out "${tmpdir}/client_ca.pem"

run_openssl req -new -newkey rsa:4096 -nodes -sha256 \
    -subj '/CN=prunemate-agent-app' \
    -keyout "${tmpdir}/client_key.pem" -out "${tmpdir}/client.csr"
printf 'basicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=clientAuth\n' \
    >"${tmpdir}/client.ext"
run_openssl x509 -req -sha256 -days 365 -CAcreateserial \
    -in "${tmpdir}/client.csr" -CA "${tmpdir}/client_ca.pem" -CAkey "${tmpdir}/client_ca.key" \
    -extfile "${tmpdir}/client.ext" -out "${tmpdir}/client_cert.pem"
run_openssl verify -CAfile "${tmpdir}/client_ca.pem" -purpose sslclient "${tmpdir}/client_cert.pem"

run_openssl req -new -newkey rsa:4096 -nodes -sha256 \
    -subj '/CN=prunemate-agent' \
    -keyout "${tmpdir}/server_key.pem" -out "${tmpdir}/server.csr"
printf '%s\n' \
    'basicConstraints=critical,CA:FALSE' \
    'keyUsage=critical,digitalSignature' \
    'extendedKeyUsage=serverAuth' \
    'subjectAltName=DNS:prunemate-agent-odroid-h3.matejhome.com,DNS:prunemate-agent-odroid-h4-ultra.matejhome.com,DNS:prunemate-agent-raspberry-pi-4b-2g.matejhome.com,DNS:prunemate-agent-raspberry-pi-4b-4g.matejhome.com' \
    >"${tmpdir}/server.ext"
run_openssl x509 -req -sha256 -days 365 -CAcreateserial \
    -in "${tmpdir}/server.csr" -CA "${tmpdir}/server_ca.pem" -CAkey "${tmpdir}/server_ca.key" \
    -extfile "${tmpdir}/server.ext" -out "${tmpdir}/server_cert.pem"
for agent in odroid-h3 odroid-h4-ultra raspberry-pi-4b-2g raspberry-pi-4b-4g; do
    agent_domain="prunemate-agent-${agent}.matejhome.com"
    run_openssl verify -CAfile "${tmpdir}/server_ca.pem" -purpose sslserver \
        -verify_hostname "${agent_domain}" "${tmpdir}/server_cert.pem"
done

printf 'prunemate:\n' >"${tmpdir}/secrets.yml"
printf '  agent:\n' >>"${tmpdir}/secrets.yml"
for field in client_ca client_cert client_key server_ca server_cert server_key; do
    printf '    %s: "%s"\n' "${field}" "$(base64 <"${tmpdir}/${field}.pem" | tr -d '\n')" >>"${tmpdir}/secrets.yml"
done
cat "${tmpdir}/secrets.yml"
