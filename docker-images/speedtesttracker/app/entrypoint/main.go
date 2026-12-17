package main

import (
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/init'
	logging.Info("Starting Speedtest Tracker")
	return process.Exec("/init")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
