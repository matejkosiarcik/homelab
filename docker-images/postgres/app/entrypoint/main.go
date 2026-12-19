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

	// exec docker-entrypoint.sh postgres -c config_file='/homelab/postgresql.conf' -c hba_file='/homelab/pg_hba.conf'
	logging.Info("Starting PostgreSQL")
	return process.Exec("docker-entrypoint.sh", "postgres", "-c", "config_file=/homelab/postgresql.conf", "-c", "hba_file=/homelab/pg_hba.conf")
}

func main() {
	entrypoint.Main(run)
}
