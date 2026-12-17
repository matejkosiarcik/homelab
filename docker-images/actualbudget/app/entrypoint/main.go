package main

import (
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/nodejs/bin/node' '/homelab/app/app.js'
	logging.Info("Starting ActualBudget")
	return process.Exec("/nodejs/bin/node", "/homelab/app/app.js")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
