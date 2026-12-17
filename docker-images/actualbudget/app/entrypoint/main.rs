use entrypoint_utils::prelude::*;
use entrypoint_utils::process;

#[entrypoint]
fn main() -> Result<()> {
    // exec '/nodejs/bin/node' '/homelab/app/app.js'
    process::exec("/nodejs/bin/node", ["/homelab/app/app.js"])
}
