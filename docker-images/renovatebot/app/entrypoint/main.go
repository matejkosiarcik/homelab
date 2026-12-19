package main

import (
	"os"
	"os/exec"

	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/status"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/logs/cron'
	// check_volume_directory 'rw' '/homelab/logs/default'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectories("/homelab/logs/cron", "/homelab/logs/default", "/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// printf 'starting\n' >'/homelab/tmpfs/status.txt'
	// chmod 0644 '/homelab/tmpfs/status.txt'
	if err := status.Starting(); err != nil {
		return err
	}

	// log INFO 'Validating Renovate config'
	// RENOVATE_CONFIG_FILE='/usr/src/app/test-config.js' renovate --dry-run=full --print-config
	// log INFO 'Renovate config is valid'
	logging.Info("Validating Renovate config")
	validate := exec.Command("renovate", "--dry-run=full", "--print-config")
	validate.Env = append(os.Environ(), "RENOVATE_CONFIG_FILE=/usr/src/app/test-config.js")
	if err := process.RunCommand(validate); err != nil {
		return err
	}
	logging.Info("Renovate config is valid")

	// CRON='0'
	// export CRON
	// CRON=1
	if err := os.Setenv("CRON", "1"); err != nil {
		return err
	}

	// printf 'started\n' >'/homelab/tmpfs/status.txt'
	if err := status.Started(); err != nil {
		return err
	}

	// exec sleep infinity
	logging.Info("Starting RenovateBot idle process")
	return process.Exec("sleep", "infinity")
}

func main() {
	entrypoint.MainWithExitCode(run)
}
