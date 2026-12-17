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
    let source = source.as_ref();
    let destination = destination.as_ref();
    render(source, destination, variables).with_context(|| {
        format!(
            "An error happened during processing of {} to {}",
            source.display(),
            destination.display()
        )
    })
}

fn render(source: &Path, destination: &Path, variables: &[(&str, &str)]) -> Result<()> {
    let input = fs::read_to_string(source)
        .with_context(|| format!("read template {}", source.display()))?;
    let mut environment: HashMap<String, String> = env::vars_os()
        .filter_map(|(name, value)| Some((name.into_string().ok()?, value.into_string().ok()?)))
        .collect();
    environment.extend(
        variables
            .iter()
            .map(|(name, value)| ((*name).into(), (*value).into())),
    );
    let protected = protect_ignored_variables(&input);
    let output =
        shellexpand::env_with_context(&protected, |name: &str| -> std::io::Result<Option<&str>> {
            if name.is_empty() {
                return Ok(None);
            }
            match environment.get(name) {
                Some(value) if value.is_empty() => Err(std::io::Error::other(format!(
                    "variable ${{{name}}} set but empty"
                ))),
                Some(value) => Ok(Some(value.as_str())),
                None => Err(std::io::Error::other(format!(
                    "variable ${{{name}}} not set"
                ))),
            }
        })
        .with_context(|| format!("expand template {}", source.display()))?;
    fs::write(destination, output.as_bytes())
        .with_context(|| format!("write rendered template {}", destination.display()))?;
    Ok(())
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
            Some('_') => !next
                .peek()
                .is_some_and(|c| *c == '_' || c.is_alphanumeric()),
            _ => false,
        };
        if ignore {
            result.push('$');
        }
    }
    result
}
