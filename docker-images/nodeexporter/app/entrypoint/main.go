package main

import (
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/usr/bin/node_exporter' '--path.rootfs=/host'
	logging.Info("Starting Node Exporter")
	return process.Exec("/usr/bin/node_exporter", "--path.rootfs=/host")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
