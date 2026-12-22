use anyhow::{Context, Result};
use rustls::{
    pki_types::{CertificateDer, PrivateKeyDer, pem::PemObject},
    sign::CertifiedKey,
};
use std::{fs, path::Path};

/// Validate a certificate and key and return their contents for change detection
pub fn fingerprint(certificate_path: impl AsRef<Path>, key_path: impl AsRef<Path>) -> Result<Vec<u8>> {
    let certificate_path = certificate_path.as_ref();
    let key_path = key_path.as_ref();
    let mut fingerprint =
        fs::read(certificate_path).with_context(|| format!("read certificate {}", certificate_path.display()))?;
    let certificate = CertificateDer::from_pem_slice(&fingerprint)
        .with_context(|| format!("parse certificate {}", certificate_path.display()))?;
    let key_bytes = fs::read(key_path).with_context(|| format!("read private key {}", key_path.display()))?;
    let key = PrivateKeyDer::from_pem_slice(&key_bytes)
        .with_context(|| format!("parse private key {}", key_path.display()))?;
    let certified_key = CertifiedKey::from_der(vec![certificate], key, &rustls::crypto::aws_lc_rs::default_provider())
        .context("load certificate and private key")?;
    certified_key
        .keys_match()
        .context("validate certificate and private key")?;
    fingerprint.extend(key_bytes);
    Ok(fingerprint)
}
