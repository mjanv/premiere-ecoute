//! Which player plays the music, and the streamer's Soloist API key.
//!
//! The choice is kept in `%APPDATA%\premiere-ecoute-player\player.txt`; the key in the Windows
//! Credential Manager, so switching back to the Spotify app does not lose it. The key is a secret:
//! it is never logged.

use crate::remote::credentials::CredentialStore;
use std::path::Path;
use std::sync::atomic::{AtomicU64, Ordering};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Choice {
    /// The Spotify desktop app, through the Windows media controls.
    SpotifyApp,
    Soloist,
}

impl Choice {
    fn wire(self) -> &'static str {
        match self {
            Self::SpotifyApp => "spotify-app",
            Self::Soloist => "soloist",
        }
    }

    pub fn label(self) -> &'static str {
        match self {
            Self::SpotifyApp => "Spotify",
            Self::Soloist => "Soloist",
        }
    }
}

pub const CHOICE_FILE: &str = "player.txt";

/// What plays: Soloist needs a key. Without a saved choice, a saved key means Soloist (it was
/// turned on before the choice existed).
pub fn effective(saved: Option<Choice>, has_key: bool) -> Choice {
    match saved {
        Some(Choice::Soloist) | None if has_key => Choice::Soloist,
        _ => Choice::SpotifyApp,
    }
}

pub fn load_choice_from(dir: &Path) -> Option<Choice> {
    match std::fs::read_to_string(dir.join(CHOICE_FILE)).ok()?.trim() {
        "soloist" => Some(Choice::Soloist),
        "spotify-app" => Some(Choice::SpotifyApp),
        _ => None,
    }
}

/// Written to a temporary file first, so a crash cannot leave half a word.
pub fn save_choice_to(dir: &Path, choice: Choice) -> std::io::Result<()> {
    std::fs::create_dir_all(dir)?;
    let tmp = dir.join(format!("{CHOICE_FILE}.tmp"));
    std::fs::write(&tmp, choice.wire())?;
    std::fs::rename(tmp, dir.join(CHOICE_FILE))
}

pub fn load_choice() -> Option<Choice> {
    load_choice_from(&crate::remote::config::dir()?)
}

/// Saves the choice; the player loop switches at its next look.
pub fn save_choice(choice: Choice, changed: &AtomicU64) -> Result<(), String> {
    let dir = crate::remote::config::dir().ok_or("cannot find where to save the choice")?;
    save_choice_to(&dir, choice).map_err(|e| format!("cannot save the choice: {e}"))?;
    changed.fetch_add(1, Ordering::Relaxed);
    Ok(())
}

/// The Credential Manager entry.
pub const TARGET: &str = "premiere-ecoute-player:soloist-api-key";
const MAX_LEN: usize = 512;

/// A key as pasted: trimmed, one printable ASCII word that cannot pass for a flag.
pub fn parse_key(input: &str) -> Result<String, String> {
    let key = input.trim();
    if key.is_empty() {
        return Err("Paste your Soloist API key".into());
    }
    let word =
        key.len() <= MAX_LEN && !key.starts_with('-') && key.chars().all(|c| c.is_ascii_graphic());
    if !word {
        return Err("This does not look like a Soloist API key".into());
    }
    Ok(key.to_string())
}

/// The saved key; a store that cannot be read counts as none.
pub fn key(store: &dyn CredentialStore) -> Option<String> {
    store.load().ok().flatten()
}

pub fn save_key(
    store: &dyn CredentialStore,
    input: &str,
    changed: &AtomicU64,
) -> Result<(), String> {
    let key = parse_key(input)?;
    store.save(&key)?;
    changed.fetch_add(1, Ordering::Relaxed);
    Ok(())
}

pub fn forget_key(store: &dyn CredentialStore, changed: &AtomicU64) -> Result<(), String> {
    store.delete()?;
    changed.fetch_add(1, Ordering::Relaxed);
    Ok(())
}

#[cfg(windows)]
pub fn store() -> crate::remote::credentials::WindowsStore {
    crate::remote::credentials::WindowsStore::named(TARGET)
}

#[cfg(test)]
mod tests;
