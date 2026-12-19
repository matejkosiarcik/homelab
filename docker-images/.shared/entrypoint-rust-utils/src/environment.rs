use anyhow::{Context, Result, bail, ensure};
use std::{
    env,
    ffi::{OsStr, OsString},
};

/// Read a non-empty UTF-8 environment variable
pub fn get(name: impl AsRef<str>) -> Result<String> {
    let name = name.as_ref();
    let value = get_utf8(name, None)?;
    ensure!(!value.is_empty(), "environment variable {name} must not be empty");
    Ok(value)
}

/// Read a UTF-8 environment variable, using the default when unset or empty
pub fn get_or_default(name: impl AsRef<str>, default: &str) -> Result<String> {
    get_utf8(name.as_ref(), Some(default))
}

fn get_utf8(name: &str, default: Option<&str>) -> Result<String> {
    match env::var(name) {
        Ok(value) if value.is_empty() => Ok(default.map_or(value, str::to_owned)),
        Ok(value) => Ok(value),
        Err(env::VarError::NotPresent) => default
            .map(str::to_owned)
            .with_context(|| format!("environment variable {name} is unset")),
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

/// Read an environment variable without requiring UTF-8, using the default when unset or empty
pub fn get_os_or_default(name: impl AsRef<str>, default: impl AsRef<OsStr>) -> OsString {
    env::var_os(name.as_ref())
        .filter(|value| !value.is_empty())
        .unwrap_or_else(|| default.as_ref().to_os_string())
}

/// Require a non-empty UTF-8 environment variable
pub fn check(name: impl AsRef<str>) -> Result<()> {
    get(name).map(drop)
}

/// Require a non-empty environment variable without requiring UTF-8
pub fn check_os(name: impl AsRef<str>) -> Result<()> {
    let name = name.as_ref();
    ensure!(!get_os(name)?.is_empty(), "environment variable {name} must not be empty");
    Ok(())
}

/// Check required environment variables in order
pub fn check_multiple<I, S>(names: I) -> Result<()>
where
    I: IntoIterator<Item = S>,
    S: AsRef<str>,
{
    names.into_iter().try_for_each(check)
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{os::unix::ffi::OsStrExt, process::Command};

    #[test]
    fn checks_environment_values() -> Result<()> {
        const MISSING: &str = "HOMELAB_TEST_ENV_MISSING";
        const EMPTY: &str = "HOMELAB_TEST_ENV_EMPTY";
        const NON_UTF8: &str = "HOMELAB_TEST_ENV_NON_UTF8";
        const VALUE: &str = "HOMELAB_TEST_ENV_VALUE";
        if env::var_os(VALUE).is_none() {
            let result = Command::new(env::current_exe()?)
                .args(["--exact", "environment::tests::checks_environment_values"])
                .env_remove(MISSING)
                .env(EMPTY, "")
                .env(NON_UTF8, OsStr::from_bytes(b"\xff"))
                .env(VALUE, "\u{e1}")
                .output()?;
            assert!(result.status.success(), "{}", String::from_utf8_lossy(&result.stdout));
            return Ok(());
        }

        assert!(check(MISSING).is_err());
        assert!(check_os(MISSING).is_err());
        assert_eq!(get_or_default(MISSING, "fallback")?, "fallback");
        assert!(get(EMPTY).is_err());
        assert!(check_os(EMPTY).is_err());
        assert_eq!(get_or_default(EMPTY, "fallback")?, "fallback");
        assert!(check(NON_UTF8).is_err());
        check_os(NON_UTF8)?;
        assert!(get_or_default(NON_UTF8, "fallback").is_err());
        assert_eq!(get(VALUE)?, "\u{e1}");
        assert_eq!(get_or_default(VALUE, "fallback")?, "\u{e1}");
        assert_eq!(get_os_or_default(MISSING, "fallback"), "fallback");
        assert_eq!(get_os_or_default(EMPTY, OsStr::from_bytes(b"\xfe")).as_bytes(), b"\xfe");
        assert_eq!(get_os_or_default(NON_UTF8, "fallback").as_bytes(), b"\xff");
        Ok(())
    }
}
