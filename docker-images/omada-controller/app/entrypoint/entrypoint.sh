#!/bin/sh
set -euf

# shellcheck source=/dev/null
. '/homelab/check-volume.sh'
check_volume_directory 'rw' '/homelab/logs/healthcheck'

printf '%s\n' 'Starting Omada Controller' >&2
exec '/entrypoint.sh' java -server -Xms128m -Xmx1024m -XX:MaxHeapFreeRatio=60 -XX:MinHeapFreeRatio=30 -XX:+HeapDumpOnOutOfMemoryError -XX:HeapDumpPath='/opt/tplink/EAPController/logs/java_heapdump.hprof' -Djava.awt.headless=true -cp '/opt/tplink/EAPController/lib/*:/opt/tplink/EAPController/properties' com.tplink.smb.omada.starter.OmadaLinuxMain
