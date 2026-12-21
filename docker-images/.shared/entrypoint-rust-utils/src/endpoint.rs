pub fn postgres_jdbc_address(url: &str) -> &str {
    let address = url.strip_prefix("jdbc:postgresql://").unwrap_or(url);
    address.split_once('?').map_or(address, |(address, _)| address)
}

pub fn tcp_address(raw_url: &str, secure_scheme: &str, default_port: &str, secure_port: &str) -> String {
    let address = raw_url.split_once("://").map_or(raw_url, |(_, rest)| rest);
    let address = address.split(['/', '?', '#']).next().unwrap_or("");
    let address = address.rsplit('@').next().unwrap_or("");
    if address.ends_with(']') || !address.contains(':') {
        let port = if raw_url.starts_with(&format!("{secure_scheme}://")) {
            secure_port
        } else {
            default_port
        };
        format!("{address}:{port}")
    } else {
        address.to_owned()
    }
}
