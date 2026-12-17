package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func main() {
	// exec '/usr/local/bin/entrypoint.sh'
	logging.Info("Starting Sockpuppet Browser")
	if err := process.Exec("/usr/local/bin/entrypoint.sh"); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
