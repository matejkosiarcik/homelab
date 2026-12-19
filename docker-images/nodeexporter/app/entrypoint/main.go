package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec '/usr/bin/node_exporter' '--path.rootfs=/host'
	logging.Info("Starting Node Exporter")
	return process.Exec("/usr/bin/node_exporter", "--path.rootfs=/host")
}

func main() {
	entrypoint.Main(run)
}
