use entrypoint_utils::prelude::*;
use entrypoint_utils::process;

mod utils;

#[entrypoint]
fn main() -> Result<()> {
    let forwarders = utils::prepare()?;
    let result = utils::supervise(&forwarders);
    drop(forwarders);
    process::exit_on_failure(result?)
}
