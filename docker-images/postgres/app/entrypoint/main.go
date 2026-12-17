package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func main() {
	// exec docker-entrypoint.sh postgres -c config_file='/homelab/postgresql.conf' -c hba_file='/homelab/pg_hba.conf'
	logging.Info("Starting PostgreSQL")
	if err := process.Exec("docker-entrypoint.sh", "postgres", "-c", "config_file=/homelab/postgresql.conf", "-c", "hba_file=/homelab/pg_hba.conf"); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
