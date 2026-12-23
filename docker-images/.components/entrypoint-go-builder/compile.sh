#!/bin/sh
set -eu

mkdir -p '/output'
go build -ldflags='-s -w -buildid=' -installsuffix cgo -o '/output/entrypoint' -buildvcs=false -trimpath '.'
strip --strip-all --remove-section='.comment' --remove-section='.note.go.buildid' --remove-section='.note.gnu.build-id' '/output/entrypoint'
chmod 0100 '/output/entrypoint'
sh '/workdir/validate-executable.sh' '/output/entrypoint'
