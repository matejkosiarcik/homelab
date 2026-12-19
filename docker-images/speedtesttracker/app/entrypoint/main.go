package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/init'
	logging.Info("Starting Speedtest Tracker")
	return process.Exec("/init")
}

func main() {
	entrypoint.Main(run)
}
