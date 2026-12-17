use ::base64::{Engine, engine::general_purpose::STANDARD};
use anyhow::{Context, Result};

/// Encode bytes using standard Base64
pub fn encode(input: impl AsRef<[u8]>) -> String {
    STANDARD.encode(input)
}

/// Decode standard Base64
pub fn decode(input: impl AsRef<[u8]>) -> Result<Vec<u8>> {
    STANDARD.decode(input).context("decode Base64")
}
