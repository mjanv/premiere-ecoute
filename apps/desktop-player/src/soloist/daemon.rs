//! Starting `soloist.exe` and finding its WebSocket. The decisions are pure and tested; the
//! process itself is in `process` (Windows only).
//!
//! The API key is passed with `--api-key`, the only way the command line documents. It is visible
//! to processes of the same user that list command lines; Spotify documents no other way.

use std::ffi::OsString;
use std::net::{IpAddr, SocketAddr};
use std::path::Path;

/// Bound to this machine only: the API has no authentication, TLS or Origin check.
const WS_BIND: &str = "127.0.0.1:0";
/// Written by Soloist in its data dir while it runs.
pub const ADDR_FILE: &str = "ws.addr";
pub const PORT_FILE: &str = "ws.port";

pub fn args(device_name: &str, api_key: &str, data_dir: &Path) -> Vec<OsString> {
    vec![
        "--device-name".into(),
        device_name.into(),
        "--api-key".into(),
        api_key.into(),
        "--data-dir".into(),
        data_dir.into(),
        "--ws".into(),
        WS_BIND.into(),
    ]
}

/// The WebSocket URL from the contents of `ws.addr` and `ws.port`. Refuses anything that is not a
/// loopback address.
pub fn endpoint(addr: &str, port: &str) -> Result<String, String> {
    let addr = addr.trim();
    let port: u16 = port
        .trim()
        .parse()
        .ok()
        .filter(|p| *p != 0)
        .ok_or_else(|| format!("Soloist wrote no usable port ({port:?})"))?;
    // `ws.addr` may hold the address alone or with its port.
    let ip = addr
        .parse::<SocketAddr>()
        .map(|s| s.ip())
        .or_else(|_| addr.parse::<IpAddr>())
        .map_err(|_| format!("Soloist wrote no usable address ({addr:?})"))?;
    if !ip.is_loopback() {
        return Err(format!("Soloist listens on {ip}, not on this machine only"));
    }
    Ok(format!("ws://{}", SocketAddr::new(ip, port)))
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Exit {
    /// Exit code 10: the build is older than 90 days and will not start again.
    Expired,
    /// Anything else: worth starting again.
    Stopped(Option<i32>),
}

impl Exit {
    pub fn from_code(code: Option<i32>) -> Self {
        match code {
            Some(10) => Self::Expired,
            code => Self::Stopped(code),
        }
    }
}

/// Where Soloist's output goes, in its home folder: the player writes it there at each start.
pub const LOG_FILE: &str = "soloist.log";

/// Days before the build stops running, from the line Soloist logs at start
/// (`client expires in 88 days`). `None` when the log does not say.
pub fn days_left(log: &str) -> Option<u32> {
    log.lines().find_map(|line| {
        let rest = line.split("client expires in ").nth(1)?;
        rest.split_whitespace().next()?.parse().ok()
    })
}

#[cfg(test)]
mod tests;
