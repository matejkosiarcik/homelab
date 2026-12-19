#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

printf '%s\n' 'Starting MongoDB' >&2
exec docker-entrypoint.sh --auth --logpath '/homelab/logs/default/mongodb.log' --tlsMode requireTLS --tlsCertificateKeyFile '/homelab/certs/mongodb-server/server.pem' --tlsCAFile '/homelab/certs/mongodb-server/ca.crt' --tlsClusterCAFile '/homelab/certs/mongodb-client/ca.crt'
