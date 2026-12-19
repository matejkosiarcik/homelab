package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/usr/bin/dozzle'
	logging.Info("Starting Dozzle")
	return process.Exec("/usr/bin/dozzle")
}

func main() {
	entrypoint.Main(run)
}
