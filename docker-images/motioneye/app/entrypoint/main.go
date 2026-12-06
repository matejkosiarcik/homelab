package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/process"
)

func main() {
	// exec '/entrypoint.sh'
	if err := process.Exec("/entrypoint.sh"); err != nil {
		fmt.Fprintln(os.Stderr, "Error:", err)
		os.Exit(1)
	}
}
