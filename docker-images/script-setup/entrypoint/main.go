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
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// printf 'starting\n' >'/homelab/tmpfs/status.txt'
	// busybox chmod 0644 '/homelab/tmpfs/status.txt'
	if err := files.WriteFileWithMode("/homelab/tmpfs/status.txt", []byte("starting\n"), 0o644); err != nil {
		return err
	}

	// log INFO 'Starting setup'
	// sh '/homelab/setup.sh'
	// log INFO 'Finished setup'
	logging.Info("Starting setup")
	setup := exec.Command("sh", "/homelab/setup.sh")
	setup.Stdin, setup.Stdout, setup.Stderr = os.Stdin, os.Stdout, os.Stderr
	if err := setup.Run(); err != nil {
		return err
	}
	logging.Info("Finished setup")

	// printf 'started\n' >'/homelab/tmpfs/status.txt'
	if err := files.WriteFileWithMode("/homelab/tmpfs/status.txt", []byte("started\n"), 0o644); err != nil {
		return err
	}

	// exec sleep infinity
	return process.Exec("sleep", "infinity")
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(process.ExitCode(err))
	}
}
