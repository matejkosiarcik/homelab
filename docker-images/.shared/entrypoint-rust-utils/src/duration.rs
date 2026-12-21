use anyhow::{Context, Result};
use std::time::Duration;

/// Parses a `sleep`-style duration: a bare number means seconds, `d` means days, and other values use Go's
/// `time.ParseDuration` units (`ns`, `us`, `ms`, `s`, `m`, `h`), which may be combined and fractional
pub fn parse(delay: &str) -> Result<Duration> {
    parse_option(delay).with_context(|| format!("invalid duration {delay:?}"))
}

fn parse_option(delay: &str) -> Option<Duration> {
    let normalized;
    let (delay, multiplier) = if let Some(days) = delay.strip_suffix('d') {
        normalized = format!("{days}h");
        (normalized.as_str(), 24)
    } else if !delay.contains(['s', 'm', 'h', 'd']) {
        normalized = format!("{delay}s");
        (normalized.as_str(), 1)
    } else {
        (delay, 1)
    };
    let magnitude = delay.strip_prefix(['+', '-']).unwrap_or(delay);
    if magnitude.is_empty() {
        return None;
    }
    let mut remaining = magnitude;
    let mut total = 0_u64;
    while !remaining.is_empty() {
        let unit_start = remaining.find(|c: char| !c.is_ascii_digit() && c != '.')?;
        let (number, unit_and_tail) = remaining.split_at(unit_start);
        let unit_end = unit_and_tail
            .find(|c: char| c.is_ascii_digit() || c == '.')
            .unwrap_or(unit_and_tail.len());
        let (unit, tail) = unit_and_tail.split_at(unit_end);
        let nanos = match unit {
            "ns" => 1,
            "us" | "µs" | "μs" => 1_000,
            "ms" => 1_000_000,
            "s" => 1_000_000_000,
            "m" => 60_000_000_000,
            "h" => 3_600_000_000_000,
            _ => return None,
        };
        let (whole, fraction) = number.split_once('.').unwrap_or((number, ""));
        if whole.is_empty() && fraction.is_empty() {
            return None;
        }
        let whole = if whole.is_empty() {
            0
        } else {
            whole.parse::<u64>().ok()?
        };
        let fraction = if fraction.is_empty() {
            0
        } else {
            let decimal = number.split_at(number.find('.')?).1.parse::<f64>().ok()?;
            (decimal * nanos as f64).trunc() as u64
        };
        total = total.checked_add(whole.checked_mul(nanos)?)?.checked_add(fraction)?;
        remaining = tail;
    }
    let total = total.checked_mul(multiplier)?;
    if total > i64::MAX as u64 || (delay.starts_with('-') && total != 0) {
        return None;
    }
    Some(Duration::from_nanos(total))
}
