use entrypoint_utils::prelude::*;
use entrypoint_utils::process;

#[entrypoint]
fn main() -> Result<()> {
    // exec nginx -e stderr -g 'daemon off;'
    process::exec("nginx", ["-e", "stderr", "-g", "daemon off;"])
}
