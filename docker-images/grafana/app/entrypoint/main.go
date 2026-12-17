package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func main() {
	// exec '/run.sh'
	logging.Info("Starting Grafana")
	if err := process.Exec("/run.sh"); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
