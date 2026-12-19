package main

import (
	"fmt"
	"os"
	"time"

	"homelab/entrypointutils/endpoint"
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// if [ -z "${PLAYWRIGHT_DRIVER_URL:-}" ]; then
	//     printf '%s\n' 'PLAYWRIGHT_DRIVER_URL must be set' >&2
	//     exit 1
	// fi
	driver := os.Getenv("PLAYWRIGHT_DRIVER_URL")
	if driver == "" {
		return fmt.Errorf("PLAYWRIGHT_DRIVER_URL must be set")
	}

	// PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_DRIVER_URL#*://}"
	// PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS%%/*}"
	// PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS%%\?*}"
	// PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS%%\#*}"
	// PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS##*@}"
	// case "${PLAYWRIGHT_DRIVER_URL}" in
	//     wss://*) PLAYWRIGHT_PROBE_PORT=443 ;;
	//     *) PLAYWRIGHT_PROBE_PORT=80 ;;
	// esac
	// case "${PLAYWRIGHT_PROBE_ADDRESS}" in
	//     \[*\]) PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS}:${PLAYWRIGHT_PROBE_PORT}" ;;
	//     *:*) ;;
	//     *) PLAYWRIGHT_PROBE_ADDRESS="${PLAYWRIGHT_PROBE_ADDRESS}:${PLAYWRIGHT_PROBE_PORT}" ;;
	// esac
	// export PLAYWRIGHT_PROBE_ADDRESS
	// printf '%s\n' 'Waiting for Playwright browser' >&2
	// if ! timeout 90s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "tcp://${PLAYWRIGHT_PROBE_ADDRESS}"}'; then
	//     printf '%s\n' 'Playwright browser did not become available within 90 seconds' >&2
	//     exit 1
	// fi
	// printf '%s\n' 'Playwright browser is available' >&2
	address := endpoint.TCPAddress(driver, "wss", "80", "443")
	if err := os.Setenv("PLAYWRIGHT_PROBE_ADDRESS", address); err != nil {
		return err
	}
	fmt.Fprintln(os.Stderr, "Waiting for Playwright browser")
	if err := healthcheck.Until(90*time.Second, `{url: "tcp://${PLAYWRIGHT_PROBE_ADDRESS}"}`); err != nil {
		return fmt.Errorf("Playwright browser did not become available within 90 seconds")
	}
	fmt.Fprintln(os.Stderr, "Playwright browser is available")

	// exec '/docker-entrypoint.sh' python './changedetection.py' -d '/datastore'
	logging.Info("Starting Changedetection")
	return process.Exec("/docker-entrypoint.sh", "python", "./changedetection.py", "-d", "/datastore")
}

func main() {
	entrypoint.Main(run)
}
