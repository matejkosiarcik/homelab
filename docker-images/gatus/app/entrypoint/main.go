package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/usr/bin/gatus'
	logging.Info("Starting Gatus")
	return process.Exec("/usr/bin/gatus")
}

func main() {
	entrypoint.Main(run)
}
