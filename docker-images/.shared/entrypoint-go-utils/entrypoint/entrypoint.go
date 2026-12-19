package entrypoint

import (
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

// Main runs an entrypoint, logs a returned error, and exits with status 1
func Main(run func() error) {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}

// MainWithExitCode runs an entrypoint, logs a returned error, and exits with a failed child's status
func MainWithExitCode(run func() error) {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(process.ExitCode(err))
	}
}
