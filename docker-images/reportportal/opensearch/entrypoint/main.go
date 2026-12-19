package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/files"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// mkdir -p '/usr/share/opensearch/config'
	// cp -R '/homelab/original/usr/share/opensearch/config/.' '/usr/share/opensearch/config'
	if err := files.CopyDirectoryContents("/homelab/original/usr/share/opensearch/config", "/usr/share/opensearch/config"); err != nil {
		return err
	}

	// exec '/usr/share/opensearch/opensearch-docker-entrypoint.sh' opensearch
	logging.Info("Starting ReportPortal OpenSearch")
	return process.Exec("/usr/share/opensearch/opensearch-docker-entrypoint.sh", "opensearch")
}

func main() {
	entrypoint.Main(run)
}
