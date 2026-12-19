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

	// exec '/usr/local/bin/entrypoint.sh'
	logging.Info("Starting Sockpuppet Browser")
	return process.Exec("/usr/local/bin/entrypoint.sh")
}

func main() {
	entrypoint.Main(run)
}
