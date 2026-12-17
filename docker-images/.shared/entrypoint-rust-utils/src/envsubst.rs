use crate::files;
use anyhow::{Context, Result};
use std::{collections::HashMap, env, fs, path::Path};

pub fn render_file(source: impl AsRef<Path>, destination: impl AsRef<Path>) -> Result<()> {
    render_file_with_env(source, destination, &[])
}

/// Render a template with additional variables without changing the process environment
pub fn render_file_with_env(
    source: impl AsRef<Path>,
    destination: impl AsRef<Path>,
    variables: &[(&str, &str)],
) -> Result<()> {
    render_file_inner(source.as_ref(), destination.as_ref(), variables, None)
}

/// Render a template and set the output mode before installing it
pub fn render_file_with_mode(source: impl AsRef<Path>, destination: impl AsRef<Path>, mode: u32) -> Result<()> {
    render_file_inner(source.as_ref(), destination.as_ref(), &[], Some(mode))
}

fn render_file_inner(source: &Path, destination: &Path, variables: &[(&str, &str)], mode: Option<u32>) -> Result<()> {
    render(source, destination, variables, mode).with_context(|| {
        format!("An error happened during processing of {} to {}", source.display(), destination.display())
    })
}

fn render(source: &Path, destination: &Path, variables: &[(&str, &str)], mode: Option<u32>) -> Result<()> {
    let input = fs::read_to_string(source).with_context(|| format!("read template {}", source.display()))?;
    let mut environment: HashMap<String, String> = env::vars_os()
        .filter_map(|(name, value)| Some((name.into_string().ok()?, value.into_string().ok()?)))
        .collect();
    environment.extend(variables.iter().map(|(name, value)| ((*name).into(), (*value).into())));
    let protected = protect_ignored_variables(&input);
    let output = shellexpand::env_with_context(&protected, |name: &str| -> std::io::Result<Option<&str>> {
        if name.is_empty() {
            return Ok(None);
        }
        match environment.get(name) {
            Some(value) if value.is_empty() => {
                Err(std::io::Error::other(format!("variable ${{{name}}} set but empty")))
            }
            Some(value) => Ok(Some(value.as_str())),
            None => Err(std::io::Error::other(format!("variable ${{{name}}} not set"))),
        }
    })
    .with_context(|| format!("expand template {}", source.display()))?;
    let parent = destination
        .parent()
        .context("render destination has no parent directory")?;
    let parent = if parent.as_os_str().is_empty() {
        Path::new(".")
    } else {
        parent
    };
    let staging = files::temporary_directory_in(parent, ".envsubst-")?;
    let rendered = staging.path().join("rendered");
    match mode {
        Some(mode) => files::write_file_with_mode(&rendered, output.as_bytes(), mode),
        None => fs::write(&rendered, output.as_bytes()).map_err(Into::into),
    }
    .with_context(|| format!("write rendered template for {}", destination.display()))?;
    fs::rename(&rendered, destination)
        .with_context(|| format!("install rendered template at {}", destination.display()))?;
    staging.close()
}

fn protect_ignored_variables(input: &str) -> String {
    let mut result = String::with_capacity(input.len());
    let mut chars = input.chars().peekable();
    while let Some(c) = chars.next() {
        result.push(c);
        if c != '$' {
            continue;
        }
        if chars.peek() == Some(&'$') {
            result.push(chars.next().unwrap());
            continue;
        }
        let mut next = chars.clone();
        if next.peek() == Some(&'{') {
            next.next();
        }
        let ignore = match next.next() {
            Some(c) if c.is_numeric() => true,
            Some('_') => !next.peek().is_some_and(|c| *c == '_' || c.is_alphanumeric()),
            _ => false,
        };
        if ignore {
            result.push('$');
        }
    }
    result
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::fs::PermissionsExt;

    #[test]
    fn renders_in_place() -> Result<()> {
        let directory = files::temporary_directory("envsubst-test-")?;
        let config = directory.path().join("config");
        fs::write(&config, "key=${TEST_KEY}\n")?;

        render_file_with_env(&config, &config, &[("TEST_KEY", "value")])?;

        assert_eq!(fs::read_to_string(config)?, "key=value\n");
        assert_eq!(fs::read_dir(directory.path())?.count(), 1);
        Ok(())
    }

    #[test]
    fn failed_render_leaves_destination_unchanged() -> Result<()> {
        let directory = files::temporary_directory("envsubst-test-")?;
        let config = directory.path().join("config");
        let template = "key=${TEST_KEY}\n";
        fs::write(&config, template)?;

        assert!(render_file_with_env(&config, &config, &[("TEST_KEY", "")]).is_err());
        assert_eq!(fs::read_to_string(config)?, template);
        assert_eq!(fs::read_dir(directory.path())?.count(), 1);
        Ok(())
    }

    #[test]
    fn installs_read_only_output() -> Result<()> {
        let directory = files::temporary_directory("envsubst-test-")?;
        let template = directory.path().join("template");
        let config = directory.path().join("config");
        fs::write(&template, "new config")?;
        files::write_file_with_mode(&config, b"old config", 0o444)?;

        render_file_with_mode(&template, &config, 0o444)?;

        assert_eq!(fs::metadata(&config)?.permissions().mode() & 0o777, 0o444);
        assert_eq!(fs::read_to_string(config)?, "new config");
        Ok(())
    }
}
