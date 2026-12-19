package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec /usr/local/bin/containerboot
	logging.Info("Starting Tailscale")
	return process.Exec("/usr/local/bin/containerboot")
}

func main() {
	entrypoint.MainWithExitCode(run)
}
