package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/process"
)

func main() {
	// exec docker-entrypoint.sh --auth --logpath '/homelab/logs/default/mongodb.log' --tlsMode requireTLS --tlsCertificateKeyFile '/homelab/certs/mongodb-server.pem' --tlsCAFile '/homelab/certs/mongodb-ca.crt' --tlsClusterCAFile '/homelab/certs/mongodb-client-ca.crt'
	if err := process.Exec("docker-entrypoint.sh", "--auth", "--logpath", "/homelab/logs/default/mongodb.log", "--tlsMode", "requireTLS", "--tlsCertificateKeyFile", "/homelab/certs/mongodb-server.pem", "--tlsCAFile", "/homelab/certs/mongodb-ca.crt", "--tlsClusterCAFile", "/homelab/certs/mongodb-client-ca.crt"); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		os.Exit(1)
	}
}
