package main

import (
	"context"
	"os"
	"time"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
	"homelab/entrypointutils/wait"
)

func run() int {
	// check_volume_directory 'rw' '/homelab/sock'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectories("/homelab/sock", "/homelab/logs/healthcheck"); err != nil {
		logging.Error(err.Error())
		return 1
	}

	// log INFO 'Checking Unbound socket availability'
	// if busybox timeout 30s busybox sh -c '
	//     set -euf
	//     until [ -e "/homelab/sock/unbound.sock" ]; do
	//         busybox sleep 1
	//     done
	// '; then
	//     true
	// else
	//     timeout_status="${?}"
	//     log ERROR 'Timeout error: Unbound socket did not become available'
	//     exit "${timeout_status}"
	// fi
	logging.Info("Checking Unbound socket availability")
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	err := wait.Until(ctx, time.Second, func(context.Context) error {
		_, err := os.Stat("/homelab/sock/unbound.sock")
		return err
	})
	cancel()
	if err != nil {
		logging.Error("Timeout error: Unbound socket did not become available")
		return 124
	}

	// log INFO 'Unbound socket is available'
	// log INFO 'Starting Unbound Prometheus exporter'
	// exec unbound_exporter -unbound.host unix:///homelab/sock/unbound.sock
	logging.Info("Unbound socket is available")
	logging.Info("Starting Unbound Prometheus exporter")
	if err := process.Exec("unbound_exporter", "-unbound.host", "unix:///homelab/sock/unbound.sock"); err != nil {
		logging.Error(err.Error())
		return 1
	}
	return 0
}

func main() {
	os.Exit(run())
}
