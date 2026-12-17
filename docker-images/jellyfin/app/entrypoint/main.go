package main

import (
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/jellyfin/jellyfin'
	logging.Info("Starting Jellyfin")
	return process.Exec("/jellyfin/jellyfin")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
