package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/envsubst"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/redis-certs'
	// check_volume_directory 'rw' '/data'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectories("/homelab/redis-certs", "/data", "/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// redis_config_input_file='/homelab/redis.conf'
	// redis_config_output_file='/homelab/tmpfs/redis.conf'
	// envsubst -no-digit -no-unset -no-empty -i "${redis_config_input_file}" -o "${redis_config_output_file}" || {
	//     log ERROR "$(printf 'An error happened during processing of %s to %s' "${redis_config_input_file}" "${redis_config_output_file}")"
	//     exit 1
	// }
	input, output := "/homelab/redis.conf", "/homelab/tmpfs/redis.conf"
	if err := envsubst.RenderFile(input, output); err != nil {
		return fmt.Errorf("An error happened during processing of %s to %s: %w", input, output, err)
	}

	// exec redis-server '/homelab/tmpfs/redis.conf'
	return process.Exec("redis-server", output)
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(1)
	}
}
