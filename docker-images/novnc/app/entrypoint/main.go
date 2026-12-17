package main

import (
	"context"
	"fmt"
	"os"
	"strconv"
	"time"

	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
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
	//     until healthcheck --endpoint "{\"url\":\"tcp://${VNC_SERVER}\"}"; do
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
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	err := healthcheck.Until(ctx, time.Second, false, `{"url":`+strconv.Quote("tcp://"+server)+`}`)
	cancel()
	if err != nil {
		logging.Error("Timeout error: VNC backend did not become available: " + server)
		return 124
	}

	// log INFO 'VNC backend is available'
	logging.Info("VNC backend is available")

	// log INFO 'Starting noVNC proxy'
	// exec novnc_proxy --listen '0.0.0.0:6080' --vnc "${VNC_SERVER}" --file-only --web-auth --auth-plugin 'BasicHTTPAuth' --auth-source "${WEB_AUTH_USERNAME}:${WEB_AUTH_PASSWORD}"
	logging.Info("Starting noVNC proxy")
	username, userSet := os.LookupEnv("WEB_AUTH_USERNAME")
	password, passwordSet := os.LookupEnv("WEB_AUTH_PASSWORD")
	if !userSet || !passwordSet || username == "" || password == "" {
		logging.Error("WEB_AUTH_USERNAME or WEB_AUTH_PASSWORD is unset or empty")
		return 1
	}
	if err := process.Exec("novnc_proxy", "--listen", "0.0.0.0:6080", "--vnc", server, "--file-only", "--web-auth", "--auth-plugin", "BasicHTTPAuth", "--auth-source", username+":"+password); err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	return 0
}

func main() {
	os.Exit(run())
}
