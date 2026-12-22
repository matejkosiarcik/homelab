use entrypoint_utils::prelude::*;
use entrypoint_utils::{logging, process, volume};

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    // check_volume_directory 'rw' '/homelab/data'
    // check_volume_directory 'rw' '/homelab/logs/healthcheck'
    volume::check_writable_directories(&["/homelab/data", "/homelab/logs/healthcheck"])?;

    // check_volume_file 'ro' '/homelab/users/users.htpasswd'
    volume::check_readonly_file("/homelab/users/users.htpasswd")?;

    // exec '/usr/bin/tinyauth'
    logging::info("Starting Tinyauth");
    process::exec_no_args("/usr/bin/tinyauth")
}
