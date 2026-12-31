use anyhow::{Context, Result, ensure};
use std::{fs, path::Path};

/// Check matching files directly inside a configuration directory
pub fn check_directory(
    directory: impl AsRef<Path>,
    extensions: &[&str],
    check: impl Fn(&Path) -> Result<()>,
) -> Result<()> {
    let directory = directory.as_ref();
    let mut paths = fs::read_dir(directory)
        .with_context(|| format!("read configuration directory {}", directory.display()))?
        .map(|entry| entry.map(|entry| entry.path()))
        .collect::<std::io::Result<Vec<_>>>()
        .with_context(|| format!("list configuration directory {}", directory.display()))?;
    paths.sort();

    for path in paths {
        if path
            .extension()
            .and_then(|extension| extension.to_str())
            .is_some_and(|ext| extensions.contains(&ext))
        {
            check(&path)?;
        }
    }

    Ok(())
}

/// Check a single CBOR value and reject trailing data
pub fn check_cbor(path: impl AsRef<Path>) -> Result<()> {
    let path = path.as_ref();
    let bytes = fs::read(path).with_context(|| format!("read CBOR configuration {}", path.display()))?;
    let mut input = bytes.as_slice();
    let _: ciborium::value::Value = ciborium::de::from_reader(&mut input)
        .with_context(|| format!("parse CBOR configuration {}", path.display()))?;
    ensure!(input.is_empty(), "trailing data in CBOR configuration {}", path.display());
    Ok(())
}

/// Check dotenv syntax without modifying the process environment
pub fn check_env(path: impl AsRef<Path>) -> Result<()> {
    let path = path.as_ref();
    let file = fs::File::open(path).with_context(|| format!("open dotenv configuration {}", path.display()))?;
    for entry in dotenvy::from_read_iter(file) {
        entry.with_context(|| format!("parse dotenv configuration {}", path.display()))?;
    }
    Ok(())
}

/// Check JSON syntax
pub fn check_json(path: impl AsRef<Path>) -> Result<()> {
    let path = path.as_ref();
    let file = fs::File::open(path).with_context(|| format!("open JSON configuration {}", path.display()))?;
    let _: serde_json::Value =
        serde_json::from_reader(file).with_context(|| format!("parse JSON configuration {}", path.display()))?;
    Ok(())
}

/// Check JSON5 syntax
pub fn check_json5(path: impl AsRef<Path>) -> Result<()> {
    let path = path.as_ref();
    let contents = fs::read_to_string(path).with_context(|| format!("read JSON5 configuration {}", path.display()))?;
    serde_json5::Deserializer::from_str(&contents)
        .with_context(|| format!("parse JSON5 configuration {}", path.display()))?;
    Ok(())
}

/// Check TOML syntax
pub fn check_toml(path: impl AsRef<Path>) -> Result<()> {
    let path = path.as_ref();
    let contents = fs::read_to_string(path).with_context(|| format!("read TOML configuration {}", path.display()))?;
    contents
        .parse::<toml::Table>()
        .with_context(|| format!("parse TOML configuration {}", path.display()))?;
    Ok(())
}

/// Check XML syntax
pub fn check_xml(path: impl AsRef<Path>) -> Result<()> {
    let path = path.as_ref();
    let contents = fs::read_to_string(path).with_context(|| format!("read XML configuration {}", path.display()))?;
    roxmltree::Document::parse(&contents).with_context(|| format!("parse XML configuration {}", path.display()))?;
    Ok(())
}

/// Check all documents in a YAML stream
pub fn check_yaml(path: impl AsRef<Path>) -> Result<()> {
    let path = path.as_ref();
    let contents = fs::read_to_string(path).with_context(|| format!("read YAML configuration {}", path.display()))?;
    yaml_rust2::YamlLoader::load_from_str(&contents)
        .with_context(|| format!("parse YAML configuration {}", path.display()))?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn check_fixture(check: impl Fn(&Path) -> Result<()>, valid: &[u8], invalid: &[u8]) -> Result<()> {
        let directory = tempfile::tempdir()?;
        let path = directory.path().join("config");
        assert!(check(&path).is_err());
        fs::write(&path, valid)?;
        check(&path)?;
        fs::write(&path, invalid)?;
        assert!(check(&path).is_err());
        Ok(())
    }

    #[test]
    fn validates_configuration_formats() -> Result<()> {
        check_fixture(|path| check_cbor(path), b"\xa1\x61a\x01", b"\xa1\x61a")?;
        check_fixture(|path| check_env(path), b"NAME='value'\n", b"NAME='unterminated\n")?;
        check_fixture(|path| check_json(path), br#"{"name": 1e9999}"#, br#"{"name": }"#)?;
        check_fixture(|path| check_json5(path), b"{name: Infinity,}", b"{name: }")?;
        check_fixture(|path| check_toml(path), b"name = 1\n", b"name = [\n")?;
        check_fixture(|path| check_xml(path), b"<config><name/></config>", b"<config><name></config>")?;
        check_fixture(|path| check_yaml(path), b"name: [1, 2]\n", b"name: [1, 2\n")?;
        Ok(())
    }

    #[test]
    fn rejects_trailing_cbor_data() -> Result<()> {
        let directory = tempfile::tempdir()?;
        let path = directory.path().join("config");
        fs::write(&path, b"\x01\x02")?;
        assert!(check_cbor(&path).is_err());
        Ok(())
    }

    #[test]
    fn checks_only_matching_files_in_directory() -> Result<()> {
        let directory = tempfile::tempdir()?;
        fs::write(directory.path().join("ignored.txt"), "not YAML: [")?;
        fs::write(directory.path().join("valid.yaml"), "name: example")?;
        check_directory(directory.path(), &["yaml", "yml"], |path| check_yaml(path))?;

        fs::write(directory.path().join("invalid.yml"), "name: [")?;
        assert!(check_directory(directory.path(), &["yaml", "yml"], |path| check_yaml(path)).is_err());
        Ok(())
    }
}
