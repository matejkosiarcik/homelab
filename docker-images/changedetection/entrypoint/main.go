package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/process"
)

func main() {
	// exec '/docker-entrypoint.sh' python './changedetection.py' -d '/datastore'
	if err := process.Exec("/docker-entrypoint.sh", "python", "./changedetection.py", "-d", "/datastore"); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
