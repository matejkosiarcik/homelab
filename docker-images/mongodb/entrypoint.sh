#!/bin/sh
set -euf

exec docker-entrypoint.sh --auth --logpath '/homelab/logs/default/mongodb.log' --tlsMode requireTLS --tlsCertificateKeyFile '/homelab/certs/mongodb-server.pem' --tlsCAFile '/homelab/certs/mongodb-ca.crt' --tlsClusterCAFile '/homelab/certs/mongodb-client-ca.crt' "${@}"
