#!/bin/sh
set -euf

exec '/bin/sh' -c 'exec java ${JAVA_OPTS} -jar "${APP_DIR}"/service-jobs-*exec.jar' "${@}"
