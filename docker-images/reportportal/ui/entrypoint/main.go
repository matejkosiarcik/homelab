package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func main() {
	// exec '/entrypoint.sh'
	logging.Info("Starting ReportPortal UI")
	if err := process.Exec("/entrypoint.sh"); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
