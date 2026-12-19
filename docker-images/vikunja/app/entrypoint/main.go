package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// exec '/app/vikunja/vikunja'
	logging.Info("Starting Vikunja")
	return process.Exec("/app/vikunja/vikunja")
}

func main() {
	entrypoint.Main(run)
}
