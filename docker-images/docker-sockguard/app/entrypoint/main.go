package main

import (
	"os"
	"os/exec"
	"time"

	"homelab/entrypointutils/envsubst"
	"homelab/entrypointutils/healthcheck"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
	"homelab/entrypointutils/wait"
)

func run() int {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	// check_volume_directory 'rw' '/homelab/tmpfs'
	if err := volume.CheckWritableDirectories("/homelab/logs/healthcheck", "/homelab/tmpfs"); err != nil {
		logging.Error(err.Error())
		return 1
	}

	// check_volume_file 'ro' '/homelab/tls-certs/client/docker-socket-proxy/ca.pem'
	// check_volume_file 'ro' '/homelab/tls-certs/client/docker-socket-proxy/cert.pem'
	// check_volume_file 'ro' '/homelab/tls-certs/client/docker-socket-proxy/key.pem'
	if err := volume.CheckReadOnlyFiles("/homelab/tls-certs/client/docker-socket-proxy/ca.pem", "/homelab/tls-certs/client/docker-socket-proxy/cert.pem", "/homelab/tls-certs/client/docker-socket-proxy/key.pem"); err != nil {
		logging.Error(err.Error())
		return 1
	}

	// log INFO 'Rendering config'
	// config_in='/homelab/sockguard.yaml'
	// config_out='/homelab/tmpfs/sockguard.yaml'
	// envsubst -no-digit -no-unset -no-empty -i "${config_in}" -o "${config_out}" || {
	logging.Info("Rendering config")
	input, output := "/homelab/sockguard.yaml", "/homelab/tmpfs/sockguard.yaml"
	if err := envsubst.RenderFile(input, output); err != nil {
		logging.Error(err.Error())
		return 1
	}

	// log INFO 'Validating config'
	// sockguard validate -c "${config_out}"
	// log INFO 'Config is valid'
	logging.Info("Validating config")
	command := exec.Command("sockguard", "validate", "-c", output)
	command.Stdout, command.Stderr = os.Stdout, os.Stderr
	if err := command.Run(); err != nil {
		return process.ExitCode(err)
	}
	logging.Info("Config is valid")

	// log INFO 'Waiting for Docker socket proxy'
	// if timeout 90 sh -c '
	//     until healthcheck --endpoint "{url: '\''https://docker-socket-proxy:2375/_ping'\'', body: '\''OK'\'', tlsServerCACert: '\''/homelab/tls-certs/client/docker-socket-proxy/ca.pem'\'', tlsClientCert: '\''/homelab/tls-certs/client/docker-socket-proxy/cert.pem'\'', tlsClientKey: '\''/homelab/tls-certs/client/docker-socket-proxy/key.pem'\''}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// '; then
	//     log INFO 'Docker socket proxy is available'
	// else
	//     timeout_status="${?}"
	//     log ERROR 'Docker socket proxy did not become available'
	//     exit "${timeout_status}"
	// fi
	logging.Info("Waiting for Docker socket proxy")
	endpoint := `{url: 'https://docker-socket-proxy:2375/_ping', body: 'OK', tlsServerCACert: '/homelab/tls-certs/client/docker-socket-proxy/ca.pem', tlsClientCert: '/homelab/tls-certs/client/docker-socket-proxy/cert.pem', tlsClientKey: '/homelab/tls-certs/client/docker-socket-proxy/key.pem'}`
	if err := healthcheck.Until(90*time.Second, endpoint); err != nil {
		logging.Error("Docker socket proxy did not become available")
		return wait.TimeoutExitCode
	}
	logging.Info("Docker socket proxy is available")

	// log INFO 'Starting Docker Sockguard'
	// exec sockguard serve -c "${config_out}"
	logging.Info("Starting Docker Sockguard")
	if err := process.Exec("sockguard", "serve", "-c", output); err != nil {
		logging.Error(err.Error())
		return 1
	}
	return 0
}

func main() {
	os.Exit(run())
}
