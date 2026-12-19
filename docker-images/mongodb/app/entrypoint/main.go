package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// exec docker-entrypoint.sh --auth --logpath '/homelab/logs/default/mongodb.log' --tlsMode requireTLS --tlsCertificateKeyFile '/homelab/certs/mongodb-server/server.pem' --tlsCAFile '/homelab/certs/mongodb-server/ca.crt' --tlsClusterCAFile '/homelab/certs/mongodb-client/ca.crt'
	logging.Info("Starting MongoDB")
	return process.Exec("docker-entrypoint.sh", "--auth", "--logpath", "/homelab/logs/default/mongodb.log", "--tlsMode", "requireTLS", "--tlsCertificateKeyFile", "/homelab/certs/mongodb-server/server.pem", "--tlsCAFile", "/homelab/certs/mongodb-server/ca.crt", "--tlsClusterCAFile", "/homelab/certs/mongodb-client/ca.crt")
}

func main() {
	entrypoint.Main(run)
}
