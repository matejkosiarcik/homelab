package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/files"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func run() error {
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
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
