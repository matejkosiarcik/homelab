use entrypoint_utils::prelude::*;
use entrypoint_utils::{base64, environment, envsubst};
use std::collections::BTreeSet;

pub(crate) fn template_variables(input: &str) -> BTreeSet<String> {
    let bytes = input.as_bytes();
    let mut variables = BTreeSet::new();
    let mut index = 0;
    while index < bytes.len() {
        if bytes[index] != b'$' {
            index += 1;
            continue;
        }
        let mut start = index + 1;
        if bytes.get(start) == Some(&b'{') {
            start += 1;
        }
        if !bytes
            .get(start)
            .is_some_and(|byte| byte.is_ascii_alphabetic() || *byte == b'_')
        {
            index += 1;
            continue;
        }
        let mut end = start + 1;
        while bytes
            .get(end)
            .is_some_and(|byte| byte.is_ascii_alphanumeric() || *byte == b'_')
        {
            end += 1;
        }
        variables.insert(input[start..end].to_owned());
        index = end;
    }
    variables
}

pub(crate) fn process_template(input: &str, output: &str, decoded_variables: &mut Vec<(String, String)>) -> Result<()> {
    let contents = std::fs::read_to_string(input).with_context(|| format!("read template {input}"))?;
    let names = template_variables(&contents);
    for name in names {
        if !name.ends_with("_ENCRYPTED") || decoded_variables.iter().any(|(decoded, _)| decoded == &name) {
            continue;
        }
        let encoded = environment::get_or_default(&name, "")?;
        let decoded = base64::decode(encoded).with_context(|| format!("Failed to base64 decode variable {name}"))?;
        let end = decoded
            .iter()
            .rposition(|byte| *byte != b'\n')
            .map_or(0, |index| index + 1);
        let value = String::from_utf8(decoded[..end].to_vec())
            .with_context(|| format!("decoded variable {name} is not valid UTF-8"))?;
        decoded_variables.push((name, value));
    }
    let variables = decoded_variables
        .iter()
        .map(|(name, value)| (name.as_str(), value.as_str()))
        .collect::<Vec<_>>();
    envsubst::render_file_with_env(input, output, &variables)
}
