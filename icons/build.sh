#!/bin/sh
set -euf

cd "$(dirname "${0}")"

sh './prebuild.sh' "${@}"
sh './build-diagrams.sh' "${@}"
sh './build-favicons.sh' "${@}"
sh './build-healthchecks.sh' "${@}"
sh './build-homepage.sh' "${@}"
