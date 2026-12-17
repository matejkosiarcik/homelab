use anyhow::{Result, bail};
use std::env;

/// Require a non-empty UTF-8 environment variable
pub fn check_required_variable(name: impl AsRef<str>) -> Result<()> {
    let name = name.as_ref();
    if !env::var(name).is_ok_and(|value| !value.is_empty()) {
        bail!("{name} unset");
    }
    Ok(())
}

/// Check required environment variables in order
pub fn check_required_variables<I, S>(names: I) -> Result<()>
where
    I: IntoIterator<Item = S>,
    S: AsRef<str>,
{
    names.into_iter().try_for_each(check_required_variable)
}
