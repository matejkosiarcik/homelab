package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// exec docker-entrypoint.sh --auth --logpath '/homelab/logs/default/mongodb.log' --tlsMode requireTLS --tlsCertificateKeyFile '/homelab/certs/mongodb-server/server.pem' --tlsCAFile '/homelab/certs/mongodb-server/ca.crt' --tlsClusterCAFile '/homelab/certs/mongodb-client/ca.crt'
	logging.Info("Starting MongoDB")
	return process.Exec("docker-entrypoint.sh", "--auth", "--logpath", "/homelab/logs/default/mongodb.log", "--tlsMode", "requireTLS", "--tlsCertificateKeyFile", "/homelab/certs/mongodb-server/server.pem", "--tlsCAFile", "/homelab/certs/mongodb-server/ca.crt", "--tlsClusterCAFile", "/homelab/certs/mongodb-client/ca.crt")
}

func main() {
	entrypoint.Main(run)
}
