package main

import (
	"os"
	"os/exec"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/data'
	if err := volume.CheckWritableDirectory("/data"); err != nil {
		return err
	}

	// log INFO 'Validating RunWisp config'
	// runwisp validate
	// log INFO 'RunWisp config is valid'
	logging.Info("Validating RunWisp config")
	validate := exec.Command("runwisp", "validate")
	validate.Stdin, validate.Stdout, validate.Stderr = os.Stdin, os.Stdout, os.Stderr
	if err := validate.Run(); err != nil {
		return err
	}
	logging.Info("RunWisp config is valid")

	// log INFO 'Starting RunWisp daemon'
	// exec runwisp daemon
	logging.Info("Starting RunWisp daemon")
	return process.Exec("runwisp", "daemon")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(process.ExitCode(err))
	}
}
