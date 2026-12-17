package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func main() {
	// exec '/opt/healthchecks/run.sh'
	logging.Info("Starting Healthchecks")
	if err := process.Exec("/opt/healthchecks/run.sh"); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
