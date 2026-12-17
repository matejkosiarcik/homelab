package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/files"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
	// printf 'starting\n' >'/homelab/tmpfs/status.txt'
	// chmod 0644 '/homelab/tmpfs/status.txt'
	if err := files.WriteFileWithMode("/homelab/tmpfs/status.txt", []byte("starting\n"), 0o644); err != nil {
		return err
	}

	// CRON='0'
	// export CRON
	if err := os.Setenv("CRON", "0"); err != nil {
		return err
	}

	// if [ "${HOMELAB_CRON_SKIP_INITIAL-}" != '1' ]; then
	//     log INFO 'Running initial cron job'
	//     sh '/homelab/cron-wrapper.sh'
	// fi
	if os.Getenv("HOMELAB_CRON_SKIP_INITIAL") != "1" {
		logging.Info("Running initial cron job")
		if err := process.Run("sh", "/homelab/cron-wrapper.sh"); err != nil {
			return err
		}
	}

	// CRON=1
	if err := os.Setenv("CRON", "1"); err != nil {
		return err
	}

	// printf 'started\n' >'/homelab/tmpfs/status.txt'
	if err := files.WriteFileWithMode("/homelab/tmpfs/status.txt", []byte("started\n"), 0o644); err != nil {
		return err
	}

	// cronfile='/homelab/crontab.cron'
	cronfile := "/homelab/crontab.cron"

	// if [ ! -e "${cronfile}" ]; then
	//     log ERROR "Crontab file ${cronfile} not found"
	//     exit 1
	// fi
	if _, err := os.Stat(cronfile); err != nil {
		return fmt.Errorf("Crontab file %s not found", cronfile)
	}

	// log INFO "Starting supercronic"
	// exec supercronic "${cronfile}"
	logging.Info("Starting supercronic")
	return process.Exec("supercronic", cronfile)
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(process.ExitCode(err))
	}
}
