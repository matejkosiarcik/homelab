#!/bin/sh
set -euf

cd "$(dirname "${0}")/.."

sh './docker-images/crossroad/app/config/app/build.sh'
sh './docker-images/pihole/app/domains/build.sh'
