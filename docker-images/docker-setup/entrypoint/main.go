package main

import (
	"context"
	"fmt"
	"os"
	"os/exec"
	"strings"
	"time"

	"homelab/entrypointutils/files"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
	"homelab/entrypointutils/wait"
)

func run() int {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		logging.Error(err.Error())
		return 1
	}

	// printf 'starting\n' >'/homelab/tmpfs/status.txt'
	// busybox chmod 0644 '/homelab/tmpfs/status.txt'
	if err := files.WriteFileWithMode("/homelab/tmpfs/status.txt", []byte("starting\n"), 0o644); err != nil {
		logging.Error(err.Error())
		return 1
	}

	// log INFO "Waiting for container ${HOMELAB_SETUP_TARGET_CONTAINER}"
	// if busybox timeout 90s busybox sh -c '
	//     set -euf
	//     until [ -n "$(docker ps --quiet --filter name="^${1}\$" --filter status=running)" ]; do
	//         busybox sleep 1
	//     done
	// ' sh "${HOMELAB_SETUP_TARGET_CONTAINER}"; then
	//     true
	// else
	//     timeout_status="${?}"
	//     log ERROR "Timeout error: Container ${HOMELAB_SETUP_TARGET_CONTAINER} did not start"
	//     exit "${timeout_status}"
	// fi
	target, ok := os.LookupEnv("HOMELAB_SETUP_TARGET_CONTAINER")
	if !ok {
		logging.Error("HOMELAB_SETUP_TARGET_CONTAINER unset")
		return 1
	}
	logging.Info("Waiting for container " + target)
	ctx, cancel := context.WithTimeout(context.Background(), 90*time.Second)
	defer cancel()
	if err := wait.Until(ctx, time.Second, func(ctx context.Context) error {
		command := exec.CommandContext(ctx, "docker", "ps", "--quiet", "--filter", "name=^"+target+"$", "--filter", "status=running")
		command.Stderr = os.Stderr
		output, err := command.Output()
		if err != nil {
			return err
		}
		if len(strings.TrimRight(string(output), "\n")) == 0 {
			return fmt.Errorf("container not running")
		}
		return nil
	}); err != nil {
		logging.Error("Timeout error: Container " + target + " did not start")
		return 124
	}

	// log INFO "Container ${HOMELAB_SETUP_TARGET_CONTAINER} found"
	logging.Info("Container " + target + " found")

	// busybox sleep "${HOMELAB_SETUP_DELAY-10}"
	delay, set := os.LookupEnv("HOMELAB_SETUP_DELAY")
	if !set {
		delay = "10"
	}
	if delay == "infinity" {
		if err := process.Exec("busybox", "sleep", "infinity"); err != nil {
			logging.Error(err.Error())
			return 1
		}
	}
	if !strings.ContainsAny(delay, "smhd") {
		delay += "s"
	} else if strings.HasSuffix(delay, "d") {
		days, err := time.ParseDuration(strings.TrimSuffix(delay, "d") + "h")
		if err != nil || days < 0 || days > time.Duration(1<<63-1)/24 {
			logging.Error("Invalid setup delay")
			return 1
		}
		time.Sleep(days * 24)
		delay = "0s"
	}
	duration, err := time.ParseDuration(delay)
	if err != nil || duration < 0 {
		logging.Error("Invalid setup delay")
		return 1
	}
	time.Sleep(duration)

	// log INFO "Starting setup in container ${HOMELAB_SETUP_TARGET_CONTAINER}"
	// if [ -n "${HOMELAB_SETUP_TARGET_USER-}" ]; then
	//     docker exec --user "${HOMELAB_SETUP_TARGET_USER}" "${HOMELAB_SETUP_TARGET_CONTAINER}" sh '/homelab/setup.sh'
	// else
	//     docker exec "${HOMELAB_SETUP_TARGET_CONTAINER}" sh '/homelab/setup.sh'
	// fi
	// log INFO "Finished setup in container ${HOMELAB_SETUP_TARGET_CONTAINER}"
	logging.Info("Starting setup in container " + target)
	args := []string{"exec"}
	if user := os.Getenv("HOMELAB_SETUP_TARGET_USER"); user != "" {
		args = append(args, "--user", user)
	}
	args = append(args, target, "sh", "/homelab/setup.sh")
	command := exec.Command("docker", args...)
	command.Stdin, command.Stdout, command.Stderr = os.Stdin, os.Stdout, os.Stderr
	if err := command.Run(); err != nil {
		return process.ExitCode(err)
	}
	logging.Info("Finished setup in container " + target)

	// printf 'started\n' >'/homelab/tmpfs/status.txt'
	if err := files.WriteFileWithMode("/homelab/tmpfs/status.txt", []byte("started\n"), 0o644); err != nil {
		logging.Error(err.Error())
		return 1
	}

	// exec busybox sleep infinity
	if err := process.Exec("busybox", "sleep", "infinity"); err != nil {
		logging.Error(err.Error())
		return 1
	}
	return 0
}

func main() {
	os.Exit(run())
}
