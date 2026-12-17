#!/bin/sh
set -euf

# Copy everything from fake to real "local.d"
mkdir -p '/usr/share/opensearch/config'
cp -R '/homelab/original/usr/share/opensearch/config/.' '/usr/share/opensearch/config'

printf '%s\n' 'Starting ReportPortal OpenSearch' >&2
exec '/usr/share/opensearch/opensearch-docker-entrypoint.sh' opensearch
