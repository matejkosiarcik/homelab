use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{logging, process, volume};
use std::process::Command;

mod utils;

const WEB_CONFIG: &str = "/homelab/tmpfs/web.yml";
const PROMETHEUS_CONFIG: &str = "/homelab/tmpfs/prometheus.yml";
const PROMETHEUS_DATA: &str = "/prometheus";

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/prometheus'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&[PROMETHEUS_DATA, "/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // process_template '/homelab/web.yml' '/homelab/tmpfs/web.yml'
    // process_template '/homelab/prometheus.yml' '/homelab/tmpfs/prometheus.yml'
    let mut decoded_variables = Vec::new();
    utils::process_template("/homelab/web.yml", WEB_CONFIG, &mut decoded_variables)?;
    utils::process_template("/homelab/prometheus.yml", PROMETHEUS_CONFIG, &mut decoded_variables)?;

    // promtool check web-config '/homelab/tmpfs/web.yml'
    process::run_check_exit("promtool", ["check", "web-config", WEB_CONFIG])?;
    // promtool check config '/homelab/tmpfs/prometheus.yml'
    process::run_check_exit("promtool", ["check", "config", PROMETHEUS_CONFIG])?;

    // exec prometheus --config.file='/homelab/tmpfs/prometheus.yml' --storage.tsdb.path='/prometheus' --storage.tsdb.retention.time=30d --web.config.file='/homelab/tmpfs/web.yml'
    logging::info("Starting Prometheus");
    let config_argument = format!("--config.file={PROMETHEUS_CONFIG}");
    let data_argument = format!("--storage.tsdb.path={PROMETHEUS_DATA}");
    let web_config_argument = format!("--web.config.file={WEB_CONFIG}");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(Command::new("prometheus").args([
        config_argument.as_str(),
        data_argument.as_str(),
        "--storage.tsdb.retention.time=30d",
        web_config_argument.as_str(),
    ]))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
