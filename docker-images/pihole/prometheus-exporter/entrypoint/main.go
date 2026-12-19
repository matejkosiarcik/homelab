package main

import (
	"fmt"
	"os"
	"strings"
	"time"

	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
	"homelab/entrypointutils/wait"
)

func run() int {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		logging.Error(err.Error())
		return 1
	}

	// log INFO 'Checking app availability'
	// insecure=false
	// case "${SKIP_TLS_VERIFICATION-false}" in
	//     1 | [tT] | [tT][rR][uU][eE]) insecure=true ;;
	//     *) true ;;
	// esac
	// if timeout 90s sh -c '
	//     set -euf
	//     until healthcheck --endpoint "${1}"; do
	//         sleep 1
	//     done
	// ' sh '<Pi-hole API endpoint>'; then
	//     true
	// else
	//     timeout_status="${?}"
	//     log ERROR "Timeout error: Pi-hole API did not become available on ${PIHOLE_HOSTNAME}:${PIHOLE_PORT}"
	//     exit "${timeout_status}"
	// fi
	logging.Info("Checking app availability")
	_, protocolSet := os.LookupEnv("PIHOLE_PROTOCOL")
	host, hostSet := os.LookupEnv("PIHOLE_HOSTNAME")
	port, portSet := os.LookupEnv("PIHOLE_PORT")
	if !protocolSet || !hostSet || !portSet {
		logging.Error("PIHOLE_PROTOCOL, PIHOLE_HOSTNAME, or PIHOLE_PORT is unset")
		return 1
	}
	skipTLS := strings.ToLower(os.Getenv("SKIP_TLS_VERIFICATION"))
	insecure := skipTLS == "1" || skipTLS == "t" || skipTLS == "true"
	endpoint := fmt.Sprintf(`{url: "${PIHOLE_PROTOCOL}://${PIHOLE_HOSTNAME}:${PIHOLE_PORT}/api/info/login", timeout: "5s", noRedirect: true, insecure: %t}`, insecure)
	if err := healthcheck.Until(90*time.Second, endpoint); err != nil {
		logging.Error("Timeout error: Pi-hole API did not become available on " + host + ":" + port)
		return wait.TimeoutExitCode
	}

	// log INFO 'App check successful'
	// log INFO 'Starting PiHole Prometheus exporter'
	// exec pihole-exporter
	logging.Info("App check successful")
	logging.Info("Starting PiHole Prometheus exporter")
	if err := process.Exec("pihole-exporter"); err != nil {
		logging.Error(err.Error())
		return 1
	}
	return 0
}

func main() {
	os.Exit(run())
}
