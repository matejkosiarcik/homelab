package main

import (
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/app/vikunja/vikunja'
	logging.Info("Starting Vikunja")
	return process.Exec("/app/vikunja/vikunja")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
