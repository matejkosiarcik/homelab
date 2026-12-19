package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/usr/bin/dumb-init' -- node 'server/server.js'
	logging.Info("Starting Uptime Kuma")
	return process.Exec("/usr/bin/dumb-init", "--", "node", "server/server.js")
}

func main() {
	entrypoint.Main(run)
}
