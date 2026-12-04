package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/process"
)

func main() {
	// exec '/run.sh'
	if err := process.Exec("/run.sh"); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
