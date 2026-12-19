package main

import (
	"homelab/entrypointutils/entrypoint"
	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
	"homelab/entrypointutils/volume"
)

func run() error {
	// check_volume_directory 'rw' '/homelab/logs/healthcheck'
	if err := volume.CheckWritableDirectory("/homelab/logs/healthcheck"); err != nil {
		return err
	}

	// exec '/entrypoint.sh' java -server -Xms128m -Xmx1024m -XX:MaxHeapFreeRatio=60 -XX:MinHeapFreeRatio=30 -XX:+HeapDumpOnOutOfMemoryError -XX:HeapDumpPath='/opt/tplink/EAPController/logs/java_heapdump.hprof' -Djava.awt.headless=true -cp '/opt/tplink/EAPController/lib/*:/opt/tplink/EAPController/properties' com.tplink.smb.omada.starter.OmadaLinuxMain
	logging.Info("Starting Omada Controller")
	return process.Exec("/entrypoint.sh",
		"java", "-server", "-Xms128m", "-Xmx1024m",
		"-XX:MaxHeapFreeRatio=60", "-XX:MinHeapFreeRatio=30",
		"-XX:+HeapDumpOnOutOfMemoryError", "-XX:HeapDumpPath=/opt/tplink/EAPController/logs/java_heapdump.hprof",
		"-Djava.awt.headless=true", "-cp", "/opt/tplink/EAPController/lib/*:/opt/tplink/EAPController/properties",
		"com.tplink.smb.omada.starter.OmadaLinuxMain",
	)
}

func main() {
	entrypoint.Main(run)
}
