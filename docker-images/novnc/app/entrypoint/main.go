package main

import (
	"fmt"
	"os"
	"strconv"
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

	// log INFO 'Checking VNC backend availability'
	// if timeout 30s sh -c '
	//     set -euf
	//     until healthcheck --endpoint "{\"url\":\"tcp://${VNC_SERVER}\"}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// '; then
	//     true
	// else
	//     timeout_status="${?}"
	//     log ERROR "Timeout error: VNC backend did not become available: ${VNC_SERVER}"
	//     exit "${timeout_status}"
	// fi
	logging.Info("Checking VNC backend availability")
	server, ok := os.LookupEnv("VNC_SERVER")
	if !ok {
		logging.Error("VNC_SERVER is unset")
		return 1
	}
	err := healthcheck.Until(30*time.Second, `{"url":`+strconv.Quote("tcp://"+server)+`}`)
	if err != nil {
		logging.Error("Timeout error: VNC backend did not become available: " + server)
		return wait.TimeoutExitCode
	}

	// log INFO 'VNC backend is available'
	logging.Info("VNC backend is available")

	username, userSet := os.LookupEnv("WEB_AUTH_USERNAME")
	password, passwordSet := os.LookupEnv("WEB_AUTH_PASSWORD")
	if !userSet || !passwordSet || username == "" || password == "" {
		logging.Error("WEB_AUTH_USERNAME or WEB_AUTH_PASSWORD is unset or empty")
		return 1
	}

	// log INFO 'Starting noVNC proxy'
	// exec novnc_proxy --listen '0.0.0.0:6080' --vnc "${VNC_SERVER}" --file-only --web-auth --auth-plugin 'BasicHTTPAuth' --auth-source "${WEB_AUTH_USERNAME}:${WEB_AUTH_PASSWORD}"
	logging.Info("Starting noVNC proxy")
	if err := process.Exec("novnc_proxy", "--listen", "0.0.0.0:6080", "--vnc", server, "--file-only", "--web-auth", "--auth-plugin", "BasicHTTPAuth", "--auth-source", username+":"+password); err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	return 0
}

func main() {
	os.Exit(run())
}
