package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/process"
)

func main() {
	// exec '/start.sh'
	if err := process.Exec("/start.sh"); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
