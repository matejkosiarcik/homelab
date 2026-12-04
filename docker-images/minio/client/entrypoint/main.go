package main

import (
	"fmt"
	"os"
	"os/exec"

	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// printf 'starting\n' >'/homelab/tmpfs/status.txt'
	if err := os.WriteFile("/homelab/tmpfs/status.txt", []byte("starting\n"), 0o666); err != nil {
		return err
	}

	// busybox sh '/homelab/main.sh'
	command := exec.Command("busybox", "sh", "/homelab/main.sh")
	command.Stdin, command.Stdout, command.Stderr = os.Stdin, os.Stdout, os.Stderr
	if err := command.Run(); err != nil {
		return err
	}

	// printf 'started\n' >'/homelab/tmpfs/status.txt'
	if err := os.WriteFile("/homelab/tmpfs/status.txt", []byte("started\n"), 0o666); err != nil {
		return err
	}

	// exec busybox sleep infinity
	return process.Exec("busybox", "sleep", "infinity")
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		os.Exit(process.ExitCode(err))
	}
}
