package main

import (
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/app/gotify-app' serve
	logging.Info("Starting Gotify")
	return process.Exec("/app/gotify-app", "serve")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
