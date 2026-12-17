package main

import (
	"fmt"
	"os"

	"homelab/entrypointutils/logging"
	"homelab/entrypointutils/process"
)

func main() {
	// exec '/entrypoint.sh' java -server -Xms128m -Xmx1024m -XX:MaxHeapFreeRatio=60 -XX:MinHeapFreeRatio=30 -XX:+HeapDumpOnOutOfMemoryError -XX:HeapDumpPath='/opt/tplink/EAPController/logs/java_heapdump.hprof' -Djava.awt.headless=true -cp '/opt/tplink/EAPController/lib/*:/opt/tplink/EAPController/properties' com.tplink.smb.omada.starter.OmadaLinuxMain
	logging.Info("Starting Omada Controller")
	if err := process.Exec("/entrypoint.sh",
		"java", "-server", "-Xms128m", "-Xmx1024m",
		"-XX:MaxHeapFreeRatio=60", "-XX:MinHeapFreeRatio=30",
		"-XX:+HeapDumpOnOutOfMemoryError", "-XX:HeapDumpPath=/opt/tplink/EAPController/logs/java_heapdump.hprof",
		"-Djava.awt.headless=true", "-cp", "/opt/tplink/EAPController/lib/*:/opt/tplink/EAPController/properties",
		"com.tplink.smb.omada.starter.OmadaLinuxMain",
	); err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
}
