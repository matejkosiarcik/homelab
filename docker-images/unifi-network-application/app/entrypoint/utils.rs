use entrypoint_utils::prelude::*;
use entrypoint_utils::{environment, files};
use std::{
    env, fs,
    os::unix::fs::PermissionsExt,
    path::{Path, PathBuf},
};

pub(crate) fn tls_parameter_end(bytes: &[u8], start: usize) -> Option<(usize, bool)> {
    if !bytes.get(start..)?.starts_with(b"tls") {
        return None;
    }
    let mut index = start + 3;
    if bytes.get(index) == Some(&b'\\') {
        index += 1;
    }
    if bytes.get(index) != Some(&b'=') {
        return None;
    }
    index += 1;
    if bytes.get(index..)?.starts_with(b"true") {
        Some((index + 4, true))
    } else if bytes.get(index..)?.starts_with(b"false") {
        Some((index + 5, false))
    } else {
        None
    }
}

pub(crate) fn has_tls_enabled(line: &str, require_boundary: bool) -> bool {
    let bytes = line.as_bytes();
    for (index, byte) in bytes.iter().enumerate() {
        if !matches!(byte, b'?' | b'&') {
            continue;
        }
        if let Some((end, true)) = tls_parameter_end(bytes, index + 1)
            && (!require_boundary || end == bytes.len() || bytes[end] == b'&')
        {
            return true;
        }
    }
    false
}

pub(crate) fn enable_tls_parameters(line: &str) -> String {
    let bytes = line.as_bytes();
    let mut output = String::with_capacity(line.len());
    let mut index = 0;
    while index < bytes.len() {
        if matches!(bytes[index], b'?' | b'&')
            && let Some((end, _)) = tls_parameter_end(bytes, index + 1)
        {
            output.push(bytes[index] as char);
            output.push_str(r"tls\=true");
            index = end;
        } else {
            let character = line[index..].chars().next().expect("index is within string");
            output.push(character);
            index += character.len_utf8();
        }
    }
    output
}

pub(crate) fn enable_mongodb_tls(path: impl AsRef<Path>) -> Result<()> {
    let path = path.as_ref();
    let Ok(metadata) = fs::metadata(path) else {
        return Ok(());
    };
    if !metadata.is_file() {
        return Ok(());
    }

    let data = fs::read_to_string(path).with_context(|| format!("read {}", path.display()))?;
    let mut valid = 0;
    let lines = data
        .split('\n')
        .map(|line| {
            if !line.starts_with("db.mongo.uri=") && !line.starts_with("statdb.mongo.uri=") {
                return line.to_owned();
            }
            let mut line = enable_tls_parameters(line);
            if !has_tls_enabled(&line, false) {
                let separator = if line.contains('?') { '&' } else { '?' };
                line.push(separator);
                line.push_str(r"tls\=true");
            }
            if has_tls_enabled(&line, true) {
                valid += 1;
            }
            line
        })
        .collect::<Vec<_>>()
        .join("\n");
    ensure!(valid == 2, "Could not enable TLS in both MongoDB URIs");
    fs::write(path, lines).with_context(|| format!("write {}", path.display()))
}

pub(crate) fn find_java() -> Result<PathBuf> {
    let path = environment::get_os_or_default("PATH", "");
    for directory in env::split_paths(&path) {
        let candidate = directory.join("java");
        let Ok(metadata) = fs::metadata(&candidate) else {
            continue;
        };
        if metadata.is_file() && metadata.permissions().mode() & 0o111 != 0 {
            return fs::canonicalize(&candidate).context("resolve java executable");
        }
    }
    bail!("java executable not found in PATH")
}

pub(crate) fn install_keystore(source: impl AsRef<Path>, destination: impl AsRef<Path>) -> Result<()> {
    let destination = destination.as_ref();
    let parent = destination
        .parent()
        .context("keystore destination has no parent directory")?;
    let temporary_directory = files::temporary_directory_in(parent, ".keystore-")?;
    let temporary = temporary_directory.path().join("keystore");
    files::copy_file(source, &temporary)?;
    files::set_mode(&temporary, 0o644)?;
    fs::rename(&temporary, destination).context("install keystore")?;
    temporary_directory.close()
}
