module homelab/couchdb-entrypoint

go 1.27.4

require (
	github.com/a8m/envsubst v1.4.3
	homelab/entrypointutils v0.0.0
)

replace homelab/entrypointutils => ../../.shared/entrypoint-go
