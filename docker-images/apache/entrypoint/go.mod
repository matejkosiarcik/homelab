module homelab/apache-entrypoint

go 1.27.4

require (
	github.com/fsnotify/fsnotify v1.9.0
	homelab/entrypointutils v0.0.0
)

require golang.org/x/sys v0.50.0 // indirect

replace homelab/entrypointutils => ../../.shared/entrypoint-go
