package main

import (
	"fmt"
	"os"
	"os/exec"

	"homelab/entrypointutils/files"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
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
	if err := files.WriteFileWithMode("/homelab/tmpfs/status.txt", []byte("starting\n"), 0o644); err != nil {
		return err
	}

	// log INFO 'Validating Renovate config'
	// RENOVATE_CONFIG_FILE='/usr/src/app/test-config.js' renovate --dry-run=full --print-config
	// log INFO 'Renovate config is valid'
	logging.Info("Validating Renovate config")
	validate := exec.Command("renovate", "--dry-run=full", "--print-config")
	validate.Env = append(os.Environ(), "RENOVATE_CONFIG_FILE=/usr/src/app/test-config.js")
	validate.Stdin, validate.Stdout, validate.Stderr = os.Stdin, os.Stdout, os.Stderr
	if err := validate.Run(); err != nil {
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
	// log INFO 'Renovatebot is sleeping now'
	if err := files.WriteFileWithMode("/homelab/tmpfs/status.txt", []byte("started\n"), 0o644); err != nil {
		return err
	}
	logging.Info("Renovatebot is sleeping now")

	// exec sleep infinity
	return process.Exec("sleep", "infinity")
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(process.ExitCode(err))
	}
}
