package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec nginx -e stderr -g 'daemon off;'
	logging.Info("Starting BentoPDF Nginx")
	return process.Exec("nginx", "-e", "stderr", "-g", "daemon off;")
}

func main() {
	entrypoint.Main(run)
}
