package main

import (
	"encoding/base64"
	"fmt"
	"os"
	"regexp"
	"sort"
	"strings"

	"homelab/entrypointutils/envsubst"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func processTemplate(input, output string, decodedVariables map[string]bool) error {
	data, err := os.ReadFile(input)
	if err != nil {
		if os.IsNotExist(err) {
			return fmt.Errorf("Template file %s not found", input)
		}
		return err
	}
	variablePattern := regexp.MustCompile(`\$\{?([A-Za-z_][A-Za-z0-9_]*)`)
	variables := make(map[string]struct{})
	for _, match := range variablePattern.FindAllStringSubmatch(string(data), -1) {
		variables[match[1]] = struct{}{}
	}
	names := make([]string, 0, len(variables))
	for name := range variables {
		names = append(names, name)
	}
	sort.Strings(names)
	for _, name := range names {
		if !strings.HasSuffix(name, "_ENCRYPTED") || decodedVariables[name] {
			continue
		}
		decoded, err := base64.StdEncoding.DecodeString(os.Getenv(name))
		if err != nil {
			return fmt.Errorf("Failed to base64 decode variable %s", name)
		}
		if err := os.Setenv(name, strings.TrimRight(string(decoded), "\n")); err != nil {
			return err
		}
		decodedVariables[name] = true
	}
	return envsubst.RenderFile(input, output)
}

func run() error {
	// check_volume_directory 'rw' '/prometheus'
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectories("/prometheus", "/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// process_template '/homelab/web.yml' '/homelab/tmpfs/web.yml'
	// process_template '/homelab/prometheus.yml' '/homelab/tmpfs/prometheus.yml'
	decodedVariables := make(map[string]bool)
	if err := processTemplate("/homelab/web.yml", "/homelab/tmpfs/web.yml", decodedVariables); err != nil {
		return err
	}
	if err := processTemplate("/homelab/prometheus.yml", "/homelab/tmpfs/prometheus.yml", decodedVariables); err != nil {
		return err
	}

	// promtool check web-config '/homelab/tmpfs/web.yml'
	// promtool check config '/homelab/tmpfs/prometheus.yml'
	for _, args := range [][]string{{"check", "web-config", "/homelab/tmpfs/web.yml"}, {"check", "config", "/homelab/tmpfs/prometheus.yml"}} {
		if err := process.Run("promtool", args...); err != nil {
			return err
		}
	}

	// exec prometheus \
	//     --config.file='/homelab/tmpfs/prometheus.yml' \
	//     --storage.tsdb.path='/prometheus' \
	//     --storage.tsdb.retention.time=30d \
	//     --web.config.file='/homelab/tmpfs/web.yml'
	logging.Info("Starting Prometheus")
	return process.Exec("prometheus", "--config.file=/homelab/tmpfs/prometheus.yml", "--storage.tsdb.path=/prometheus", "--storage.tsdb.retention.time=30d", "--web.config.file=/homelab/tmpfs/web.yml")
}

func main() {
	if err := run(); err != nil {
		logging.Error(err.Error())
		os.Exit(process.ExitCode(err))
	}
}
