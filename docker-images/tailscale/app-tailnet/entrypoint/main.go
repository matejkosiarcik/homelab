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

	// exec /usr/local/bin/containerboot
	logging.Info("Starting Tailscale")
	return process.Exec("/usr/local/bin/containerboot")
}

func main() {
	entrypoint.MainWithExitCode(run)
}
