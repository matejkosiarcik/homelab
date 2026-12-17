#!/bin/sh
set -euf

printf '%s\n' 'Starting BentoPDF Nginx' >&2
exec nginx -e stderr -g 'daemon off;'
