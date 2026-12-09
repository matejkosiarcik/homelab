package main

import (
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec nginx -e stderr -g 'daemon off;'
	return process.Exec("nginx", "-e", "stderr", "-g", "daemon off;")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
