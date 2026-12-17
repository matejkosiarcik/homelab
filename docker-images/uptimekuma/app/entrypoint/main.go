package main

import (
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/usr/bin/dumb-init' -- node 'server/server.js'
	logging.Info("Starting Uptime Kuma")
	return process.Exec("/usr/bin/dumb-init", "--", "node", "server/server.js")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
