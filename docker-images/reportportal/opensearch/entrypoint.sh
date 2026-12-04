#!/bin/sh
set -euf

# Copy everything from fake to real "local.d"
mkdir -p '/usr/share/opensearch/config'
cp -R '/homelab/original/usr/share/opensearch/config/.' '/usr/share/opensearch/config'

exec '/usr/share/opensearch/opensearch-docker-entrypoint.sh' opensearch "${@}"
