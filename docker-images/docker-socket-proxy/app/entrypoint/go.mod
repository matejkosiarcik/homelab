module homelab/docker-socket-proxy-entrypoint

go 1.27.4

require homelab/entrypointutils v0.0.0

require github.com/a8m/envsubst v1.4.3 // indirect

replace homelab/entrypointutils => ../../../.shared/entrypoint-go-utils
