use entrypoint_utils::prelude::*;
use entrypoint_utils::process;

mod utils;

const CONFIG: &str = "/homelab/tmpfs/smb.conf";
const SMBD_LOG: &str = "/var/log/samba_smbd/samba_smbd.log";
const STATUSD_LOG: &str = "/var/log/samba_statusd/samba_statusd.log";
const EXPORTER_LOG: &str = "/var/log/samba_exporter/samba_exporter.log";

#[entrypoint]
fn main() -> Result<()> {
    let forwarders = utils::prepare()?;
    let result = utils::supervise(&forwarders);
    drop(forwarders);
    process::exit_on_failure(result?)
}
