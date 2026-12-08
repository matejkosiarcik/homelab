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
	// check_volume_directory 'rw' '/var/lib/registry'
	if err := volume.CheckWritableDirectory("/var/lib/registry"); err != nil {
		return err
	}

	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// log INFO 'Waiting for Redis to be available'
	// if ! timeout 90s sh -c '
	//     until healthcheck --endpoint "${1}" >"/dev/null" 2>&1; do
	//         sleep 1
	//     done
	// ' sh '{url: "rediss://redis", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}'; then
	//     log ERROR 'Redis did not become available'
	//     exit 1
	// fi
	logging.Info("Waiting for Redis to be available")
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	if err := healthcheck.Until(ctx, time.Second, true, `{url: "rediss://redis", password: "${REDIS_PASSWORD}", tlsServerCACert: "/homelab/certs/redis-server/ca.crt", tlsClientCert: "/homelab/certs/redis-client/app/client.crt", tlsClientKey: "/homelab/certs/redis-client/app/client.key"}`); err != nil {
		return fmt.Errorf("Redis did not become available")
	}

	// log INFO 'Redis is available'
	logging.Info("Redis is available")

	// registry_config_input_file='/homelab/config.yml'
	// registry_config_output_file='/homelab/tmpfs/config.yml'
	// envsubst -no-digit -no-unset -no-empty -i "${registry_config_input_file}" -o "${registry_config_output_file}" || {
	input, output := "/homelab/config.yml", "/homelab/tmpfs/config.yml"
	if err := envsubst.RenderFile(input, output); err != nil {
		return err
	}

	// exec registry serve "${registry_config_output_file}"
	return process.Exec("registry", "serve", output)
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
