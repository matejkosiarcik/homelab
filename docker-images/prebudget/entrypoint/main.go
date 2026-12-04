package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/process"
)

func main() {
	// exec node '/homelab/dist/main.js'
	if err := process.Exec("node", "/homelab/dist/main.js"); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
