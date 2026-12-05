package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/envsubst"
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

	// wayvnc_config_input_file='/homelab/config.txt'
	// wayvnc_config_output_file='/homelab/tmpfs/config.txt'
	// envsubst -no-digit -no-unset -no-empty -i "${wayvnc_config_input_file}" -o "${wayvnc_config_output_file}" || {
	//     log ERROR "$(printf 'An error happened during processing of %s to %s' "${wayvnc_config_input_file}" "${wayvnc_config_output_file}")"
	//     exit 1
	// }
	input, output := "/homelab/config.txt", "/homelab/tmpfs/config.txt"
	if err := envsubst.RenderFile(input, output); err != nil {
		return fmt.Errorf("An error happened during processing of %s to %s: %w", input, output, err)
	}

	// cp '/homelab/rsa_key.pem' '/homelab/tmpfs/rsa_key.pem'
	// cp '/homelab/rsa_key.pem.pub' '/homelab/tmpfs/rsa_key.pem.pub'
	if err := files.CopyFile("/homelab/rsa_key.pem", "/homelab/tmpfs/rsa_key.pem"); err != nil {
		return err
	}
	if err := files.CopyFile("/homelab/rsa_key.pem.pub", "/homelab/tmpfs/rsa_key.pem.pub"); err != nil {
		return err
	}

	// exec wayvnc --config "${wayvnc_config_output_file}" ${@}
	args := append([]string{"-c", `exec wayvnc --config '/homelab/tmpfs/config.txt' ${@}`, "sh"}, os.Args[1:]...)
	return process.Exec("sh", args...)
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(process.ExitCode(err))
	}
}
