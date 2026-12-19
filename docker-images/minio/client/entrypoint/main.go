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

	// sh '/homelab/main.sh'
	logging.Info("Starting MinIO Client")
	if err := process.Run("busybox", "sh", "/homelab/main.sh"); err != nil {
		return err
	}

	// printf 'started\n' >'/homelab/tmpfs/status.txt'
	if err := status.Started(); err != nil {
		return err
	}

	// exec sleep infinity
	return process.Exec("busybox", "sleep", "infinity")
}

func main() {
	entrypoint.MainWithExitCode(run)
}
