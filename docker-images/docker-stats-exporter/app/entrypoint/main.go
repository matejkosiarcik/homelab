package main

import (
	"fmt"
	"os"
	"os/exec"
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

	// stunnel '/homelab/stunnel.conf' &
	stunnel := exec.Command("stunnel", "/homelab/stunnel.conf")
	stunnel.Stdout, stunnel.Stderr = os.Stdout, os.Stderr
	if err := stunnel.Start(); err != nil {
		fmt.Fprintln(os.Stderr, err)
	}

	// log INFO 'Checking Docker API availability'
	// if timeout 90s sh -c '
	//     set -euf
	//     until healthcheck --endpoint "${1}"; do
	//         sleep 1
	//     done
	// ' sh '<Docker API endpoint>'; then
	//     true
	// else
	//     timeout_status="${?}"
	//     log ERROR "Timeout error: Docker API did not become available on ${DOCKERSTATS_HOSTIP}:${DOCKERSTATS_HOSTPORT}"
	//     exit "${timeout_status}"
	// fi
	logging.Info("Checking Docker API availability")
	host, hostSet := os.LookupEnv("DOCKERSTATS_HOSTIP")
	port, portSet := os.LookupEnv("DOCKERSTATS_HOSTPORT")
	if !hostSet || !portSet {
		logging.Error("DOCKERSTATS_HOSTIP or DOCKERSTATS_HOSTPORT unset")
		return 1
	}
	endpoint := `{url: "http://${DOCKERSTATS_HOSTIP}:${DOCKERSTATS_HOSTPORT}/containers/json", timeout: "5s", noRedirect: true}`
	if err := healthcheck.Until(90*time.Second, endpoint); err != nil {
		logging.Error(fmt.Sprintf("Timeout error: Docker API did not become available on %s:%s", host, port))
		return wait.TimeoutExitCode
	}

	// log INFO 'Docker API is available'
	logging.Info("Docker API is available")

	// log INFO 'Starting Docker Stats exporter'
	// exec node '/homelab/app/docker_stats_exporter.js'
	logging.Info("Starting Docker Stats exporter")
	if err := process.Exec("node", "/homelab/app/docker_stats_exporter.js"); err != nil {
		logging.Error(err.Error())
		return 1
	}
	return 0
}

func main() {
	os.Exit(run())
}
