#!/bin/sh
set -euf

exec nginx -e stderr -g 'daemon off;'
