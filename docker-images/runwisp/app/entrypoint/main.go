package main

import (
	"context"
	"fmt"
	"os"
	"time"

	"homelab/entrypointutils/envsubst"
	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/data'
	if err := volume.CheckWritableDirectory("/data"); err != nil {
		return err
	}

	// log INFO 'Waiting for Docker API through SockGuard'
	// if ! timeout 90s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "https://docker-sockguard:2375/_ping", body: "OK", tlsServerCACert: "/homelab/tls-certs/client/docker-sockguard/ca.pem", tlsClientCert: "/homelab/tls-certs/client/docker-sockguard/cert.pem", tlsClientKey: "/homelab/tls-certs/client/docker-sockguard/key.pem"}'; then
	//     log ERROR 'Docker API did not become available through SockGuard'
	//     exit 1
	// fi
	logging.Info("Waiting for Docker API through SockGuard")
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	endpoint := `{url: "https://docker-sockguard:2375/_ping", body: "OK", tlsServerCACert: "/homelab/tls-certs/client/docker-sockguard/ca.pem", tlsClientCert: "/homelab/tls-certs/client/docker-sockguard/cert.pem", tlsClientKey: "/homelab/tls-certs/client/docker-sockguard/key.pem"}`
	if err := healthcheck.Until(ctx, time.Second, true, endpoint); err != nil {
		return fmt.Errorf("Docker API did not become available through SockGuard")
	}

	// log INFO 'Docker API is available'
	logging.Info("Docker API is available")

	// log INFO 'Rendering RunWisp config'
	// config_in='/homelab/runwisp.toml'
	// if [ -z "${RUNWISP_CONFIG:-}" ]; then
	//     log ERROR 'RUNWISP_CONFIG is unset'
	//     exit 1
	// fi
	// config_out="${RUNWISP_CONFIG}"
	// envsubst -no-digit -no-unset -no-empty -i "${config_in}" -o "${config_out}" || {
	//     log ERROR "$(printf 'An error happened during processing of %s to %s' "${config_in}" "${config_out}")"
	//     exit 1
	// }
	// chmod 0600 "${config_out}"
	// log INFO 'RunWisp config rendered successfully'
	logging.Info("Rendering RunWisp config")
	configPath := os.Getenv("RUNWISP_CONFIG")
	if configPath == "" {
		return fmt.Errorf("RUNWISP_CONFIG is unset")
	}
	if err := envsubst.RenderFile("/homelab/runwisp.toml", configPath); err != nil {
		return err
	}
	if err := os.Chmod(configPath, 0o600); err != nil {
		return fmt.Errorf("set RunWisp config permissions: %w", err)
	}
	logging.Info("RunWisp config rendered successfully")

	// log INFO 'Validating RunWisp config'
	// runwisp validate
	// log INFO 'RunWisp config is valid'
	logging.Info("Validating RunWisp config")
	if err := process.Run("runwisp", "validate"); err != nil {
		return err
	}
	logging.Info("RunWisp config is valid")

	// log INFO 'Starting RunWisp daemon'
	// exec runwisp daemon
	logging.Info("Starting RunWisp daemon")
	return process.Exec("runwisp", "daemon")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(process.ExitCode(err))
	}
}
