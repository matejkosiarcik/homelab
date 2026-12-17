package main

import (
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec /usr/local/bin/containerboot
	logging.Info("Starting Tailscale")
	return process.Exec("/usr/local/bin/containerboot")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(process.ExitCode(err))
	}
}
