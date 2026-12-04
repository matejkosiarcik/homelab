package main

import (
	"encoding/base64"
	"fmt"
	"os"
	"os/exec"
	"regexp"
	"sort"
	"strings"

	"homelab/entrypointutils/envsubst"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func processTemplate(input, output string) error {
	data, err := os.ReadFile(input)
	if err != nil {
		if os.IsNotExist(err) {
			return fmt.Errorf("Template file %s not found", input)
		}
		return err
	}
	variablePattern := regexp.MustCompile(`.*\$\{?([A-Za-z_][A-Za-z0-9_]*)`)
	variables := make(map[string]struct{})
	for _, line := range strings.Split(string(data), "\n") {
		match := variablePattern.FindStringSubmatch(line)
		if len(match) > 1 {
			variables[match[1]] = struct{}{}
		}
	}
	names := make([]string, 0, len(variables))
	for name := range variables {
		names = append(names, name)
	}
	sort.Strings(names)
	for _, name := range names {
		if !strings.HasSuffix(name, "_ENCRYPTED") {
			continue
		}
		decoded, err := base64.StdEncoding.DecodeString(os.Getenv(name))
		if err != nil {
			return fmt.Errorf("Failed to base64 decode variable %s", name)
		}
		if err := os.Setenv(name, strings.TrimRight(string(decoded), "\n")); err != nil {
			return err
		}
	}
	if err := envsubst.RenderFile(input, output); err != nil {
		return fmt.Errorf("An error happened during processing of %s to %s: %w", input, output, err)
	}
	return nil
}

func run() error {
	// check_volume_directory 'rw' '/prometheus'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectories("/prometheus", "/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// process_template '/homelab/web.yml' '/homelab/tmpfs/web.yml'
	// process_template '/homelab/prometheus.yml' '/homelab/tmpfs/prometheus.yml'
	if err := processTemplate("/homelab/web.yml", "/homelab/tmpfs/web.yml"); err != nil {
		return err
	}
	if err := processTemplate("/homelab/prometheus.yml", "/homelab/tmpfs/prometheus.yml"); err != nil {
		return err
	}

	// promtool check web-config '/homelab/tmpfs/web.yml'
	// promtool check config '/homelab/tmpfs/prometheus.yml'
	for _, args := range [][]string{{"check", "web-config", "/homelab/tmpfs/web.yml"}, {"check", "config", "/homelab/tmpfs/prometheus.yml"}} {
		command := exec.Command("promtool", args...)
		command.Stdin, command.Stdout, command.Stderr = os.Stdin, os.Stdout, os.Stderr
		if err := command.Run(); err != nil {
			return err
		}
	}

	// exec prometheus \
	//     --config.file='/homelab/tmpfs/prometheus.yml' \
	//     --storage.tsdb.path='/prometheus' \
	//     --storage.tsdb.retention.time=30d \
	//     --web.config.file='/homelab/tmpfs/web.yml'
	return process.Exec("prometheus", "--config.file=/homelab/tmpfs/prometheus.yml", "--storage.tsdb.path=/prometheus", "--storage.tsdb.retention.time=30d", "--web.config.file=/homelab/tmpfs/web.yml")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(process.ExitCode(err))
	}
}
