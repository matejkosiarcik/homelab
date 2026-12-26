use entrypoint_utils::prelude::*;
use entrypoint_utils::supervisor::Supervisor;
use entrypoint_utils::{logging, process, volume};
use std::process::Command;

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/data'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&["/homelab/data", "/homelab/logs/entrypoint", "/homelab/logs/healthcheck"])?;

    // check_volume_file 'ro' '/homelab/users/users.htpasswd'
    volume::check_readonly_file("/homelab/users/users.htpasswd")?;

    // exec '/usr/bin/tinyauth'
    logging::info("Starting Tinyauth");
    let mut supervisor = Supervisor::new(false)?;
    supervisor.start_main_forwarding(&mut Command::new("/usr/bin/tinyauth"))?;
    let code = supervisor.run_forever()?;
    drop(supervisor);
    process::exit_on_failure(code)
}
