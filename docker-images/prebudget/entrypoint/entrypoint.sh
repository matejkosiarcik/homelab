#!/bin/sh
set -euf

printf '%s\n' 'Starting PreBudget' >&2
exec node '/homelab/dist/main.js'
