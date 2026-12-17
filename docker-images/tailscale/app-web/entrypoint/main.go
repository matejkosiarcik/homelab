package main

import (
	"context"
	"errors"
	"os"
	"time"

	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/wait"
)

const socketPath = "/homelab/socket/tailscaled.sock"

func run() error {
	// log INFO 'Waiting for Tailscale'
	logging.Info("Waiting for Tailscale")

	// if ! timeout 90s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh "{url: 'http://app-tailnet:9002/healthz', timeout: '5s'}"; then
	//     log ERROR 'Tailscale did not become available within 90 seconds'
	//     exit 1
	// fi
	if err := healthcheck.Until(90*time.Second, "{url: 'http://app-tailnet:9002/healthz', timeout: '5s'}"); err != nil {
		return errors.New("Tailscale did not become available within 90 seconds")
	}

	// log INFO 'Tailscale is available'
	logging.Info("Tailscale is available")

	// log INFO 'Waiting for Tailscale socket'
	// if ! timeout 90s sh -c '
	//     until [ -e "/homelab/socket/tailscaled.sock" ]; do
	//         sleep 1
	//     done
	// '; then
	//     log ERROR 'Tailscale socket did not become available within 90 seconds'
	//     exit 1
	// fi
	logging.Info("Waiting for Tailscale socket")
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	err := wait.Until(ctx, time.Second, func(context.Context) error {
		_, err := os.Stat(socketPath)
		return err
	})
	cancel()
	if err != nil {
		return errors.New("Tailscale socket did not become available within 90 seconds")
	}

	// log INFO 'Tailscale socket is available'
	logging.Info("Tailscale socket is available")

	// exec tailscale --socket=/homelab/socket/tailscaled.sock web --listen=0.0.0.0:8088 --origin="${HOMELAB_APP_EXTERNAL_URL}"
	logging.Info("Starting Tailscale Web UI")
	return process.Exec("tailscale", "--socket="+socketPath, "web", "--listen=0.0.0.0:8088", "--origin="+os.Getenv("HOMELAB_APP_EXTERNAL_URL"))
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(process.ExitCode(err))
	}
}
