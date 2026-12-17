#!/bin/sh
set -euf

printf '%s\n' 'Starting MongoDB' >&2
exec docker-entrypoint.sh --auth --logpath '/homelab/logs/default/mongodb.log' --tlsMode requireTLS --tlsCertificateKeyFile '/homelab/certs/mongodb-server/server.pem' --tlsCAFile '/homelab/certs/mongodb-server/ca.crt' --tlsClusterCAFile '/homelab/certs/mongodb-client/ca.crt'
