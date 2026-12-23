#!/bin/sh
set -eu

go mod edit -replace=homelab/entrypointutils=/workdir/.shared/entrypoint-go-utils
retry --times=3 -- go mod download
