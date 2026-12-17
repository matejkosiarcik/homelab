use anyhow::{Context, Result, bail, ensure};
use std::{env, ffi::OsString};

/// Read a UTF-8 environment variable
pub fn get(name: impl AsRef<str>) -> Result<String> {
    let name = name.as_ref();
    match env::var(name) {
        Ok(value) => Ok(value),
        Err(env::VarError::NotPresent) => bail!("environment variable {name} is unset"),
        Err(env::VarError::NotUnicode(_)) => {
            bail!("environment variable {name} is not valid UTF-8")
        }
    }
}

/// Read an environment variable without requiring UTF-8
pub fn get_os(name: impl AsRef<str>) -> Result<OsString> {
    let name = name.as_ref();
    env::var_os(name).with_context(|| format!("environment variable {name} is unset"))
}

/// Read a non-empty UTF-8 environment variable
pub fn get_require_nonempty(name: impl AsRef<str>) -> Result<String> {
    let name = name.as_ref();
    let value = get(name)?;
    ensure!(
        !value.is_empty(),
        "environment variable {name} must not be empty"
    );
    Ok(value)
}

/// Require a non-empty UTF-8 environment variable
pub fn check_required_variable(name: impl AsRef<str>) -> Result<()> {
    get_require_nonempty(name).map(drop)
}

/// Check required environment variables in order
pub fn check_required_variables<I, S>(names: I) -> Result<()>
where
    I: IntoIterator<Item = S>,
    S: AsRef<str>,
{
    names.into_iter().try_for_each(check_required_variable)
}
