use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    volume::check_writable_directories(&["/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // exec '/entrypoint.sh' java -server -Xms128m -Xmx1024m -XX:MaxHeapFreeRatio=60 -XX:MinHeapFreeRatio=30 -XX:+HeapDumpOnOutOfMemoryError -XX:HeapDumpPath='/opt/tplink/EAPController/logs/java_heapdump.hprof' -Djava.awt.headless=true -cp '/opt/tplink/EAPController/lib/*:/opt/tplink/EAPController/properties' com.tplink.smb.omada.starter.OmadaLinuxMain
    logging::info("Starting Omada Controller");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("/entrypoint.sh").args([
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
    ]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
