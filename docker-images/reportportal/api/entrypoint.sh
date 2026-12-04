#!/bin/sh
set -euf

exec sh -c 'java ${JAVA_OPTS} -jar "${APP_DIR}"/service-api-*exec.jar' "${@}"
