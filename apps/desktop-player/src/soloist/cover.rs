//! The cover of what Soloist plays. Soloist gives a URL, not the image: it is downloaded on a
//! thread of its own, once per track, so the player loop never waits for the network.

use crate::artwork::Artwork;
use std::sync::mpsc::{Receiver, TryRecvError};
use std::time::Duration;

const TIMEOUT: Duration = Duration::from_secs(10);
const MAX_BYTES: u64 = 8 * 1024 * 1024;

pub type Fetch = fn(&str) -> Option<Artwork>;

pub struct Covers {
    url: Option<String>,
    artwork: Option<Artwork>,
    pending: Option<Receiver<Option<Artwork>>>,
    fetch: Fetch,
}

impl Default for Covers {
    fn default() -> Self {
        Self::with_fetch(download)
    }
}

impl Covers {
    pub fn with_fetch(fetch: Fetch) -> Self {
        Self {
            url: None,
            artwork: None,
            pending: None,
            fetch,
        }
    }

    /// The cover at `url`, once downloaded; starts the download when `url` changes. Only HTTPS
    /// URLs are fetched.
    pub fn artwork_for(&mut self, url: Option<&str>) -> Option<Artwork> {
        if self.url.as_deref() != url {
            self.url = url.map(str::to_string);
            self.artwork = None;
            self.pending = url.filter(|u| u.starts_with("https://")).map(|u| {
                let (tx, rx) = std::sync::mpsc::channel();
                let (u, fetch) = (u.to_string(), self.fetch);
                std::thread::spawn(move || {
                    let _ = tx.send(fetch(&u));
                });
                rx
            });
        }
        if let Some(rx) = &self.pending {
            match rx.try_recv() {
                Ok(artwork) => {
                    self.artwork = artwork;
                    self.pending = None;
                }
                Err(TryRecvError::Disconnected) => self.pending = None,
                Err(TryRecvError::Empty) => {}
            }
        }
        self.artwork.clone()
    }
}

fn download(url: &str) -> Option<Artwork> {
    let agent: ureq::Agent = ureq::Agent::config_builder()
        .timeout_global(Some(TIMEOUT))
        .build()
        .into();
    let mut response = agent.get(url).call().ok()?;
    let bytes = response
        .body_mut()
        .with_config()
        .limit(MAX_BYTES)
        .read_to_vec()
        .ok()?;
    Artwork::from_bytes(bytes)
}

#[cfg(test)]
mod tests;
