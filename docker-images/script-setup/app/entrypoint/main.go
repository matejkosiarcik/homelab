package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/status"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// printf 'starting\n' >'/homelab/tmpfs/status.txt'
	// chmod 0644 '/homelab/tmpfs/status.txt'
	if err := status.Starting(); err != nil {
		return err
	}

	// log INFO 'Starting script setup'
	// sh '/homelab/setup.sh'
	// log INFO 'Finished setup'
	logging.Info("Starting script setup")
	if err := process.Run("sh", "/homelab/setup.sh"); err != nil {
		return err
	}
	logging.Info("Finished setup")

	// printf 'started\n' >'/homelab/tmpfs/status.txt'
	if err := status.Started(); err != nil {
		return err
	}

	// exec sleep infinity
	return process.Exec("sleep", "infinity")
}

func main() {
	entrypoint.MainWithExitCode(run)
}
