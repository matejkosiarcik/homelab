package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/init'
	logging.Info("Starting Tvheadend")
	return process.Exec("/init")
}

func main() {
	entrypoint.Main(run)
}
