package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/jellyfin/jellyfin'
	logging.Info("Starting Jellyfin")
	return process.Exec("/jellyfin/jellyfin")
}

func main() {
	entrypoint.Main(run)
}
