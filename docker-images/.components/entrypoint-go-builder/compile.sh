#!/bin/sh
set -eu

# shellcheck disable=SC2089,SC2090
case "${HOMELAB_BUILD_ENV:-dev}" in
    dev) export GOFLAGS="'-gcflags=all=-N -l'" ;;
    prod) export GOFLAGS='' ;;
    *) printf 'Unsupported build environment: %s\n' "${HOMELAB_BUILD_ENV}" >&2; exit 1 ;;
esac

mkdir -p '/output'
go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.'
strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint'
chmod 0100 '/output/entrypoint'
sh '/workdir/validate-executable.sh' '/output/entrypoint'
