use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directory("/homelab/logs/healthcheck")?;

    // exec '/entrypoint.sh' java -server -Xms128m -Xmx1024m -XX:MaxHeapFreeRatio=60 -XX:MinHeapFreeRatio=30 -XX:+HeapDumpOnOutOfMemoryError -XX:HeapDumpPath='/opt/tplink/EAPController/logs/java_heapdump.hprof' -Djava.awt.headless=true -cp '/opt/tplink/EAPController/lib/*:/opt/tplink/EAPController/properties' com.tplink.smb.omada.starter.OmadaLinuxMain
    logging::info("Starting Omada Controller");
    process::exec(
        "/entrypoint.sh",
        [
            "java",
            "-server",
            "-Xms128m",
            "-Xmx1024m",
            "-XX:MaxHeapFreeRatio=60",
            "-XX:MinHeapFreeRatio=30",
            "-XX:+HeapDumpOnOutOfMemoryError",
            "-XX:HeapDumpPath=/opt/tplink/EAPController/logs/java_heapdump.hprof",
            "-Djava.awt.headless=true",
            "-cp",
            "/opt/tplink/EAPController/lib/*:/opt/tplink/EAPController/properties",
            "com.tplink.smb.omada.starter.OmadaLinuxMain",
        ],
    )
}
