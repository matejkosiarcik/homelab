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

	// exec '/usr/bin/gatus'
	logging.Info("Starting Gatus")
	return process.Exec("/usr/bin/gatus")
}

func main() {
	entrypoint.Main(run)
}
