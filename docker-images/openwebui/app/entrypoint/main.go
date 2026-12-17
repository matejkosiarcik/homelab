package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/files"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/data'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectories("/homelab/data", "/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// mkdir -p '/app/backend/open_webui/static'
	// cp -R '/homelab/original/app/backend/open_webui/static/.' '/app/backend/open_webui/static'
	if err := files.CopyDirectoryContents("/homelab/original/app/backend/open_webui/static", "/app/backend/open_webui/static"); err != nil {
		return err
	}

	// exec bash '/app/backend/start.sh'
	logging.Info("Starting Open WebUI")
	return process.Exec("bash", "/app/backend/start.sh")
}

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
