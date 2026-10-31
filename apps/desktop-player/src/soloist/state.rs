//! Folds Soloist's events into the `Snapshot` the rest of the player reads. Pure: the caller
//! passes the wall clock (Unix epoch ms, the clock Soloist stamps positions with).

use super::protocol::{Event, Item, Options, Position, Status};
use crate::player::{Playback, Snapshot};
use std::time::Duration;

#[derive(Default)]
pub struct Live {
    /// `None` until the first `auth_state`: `(logged_in, device_name)`.
    auth: Option<(bool, String)>,
    active: bool,
    status: Status,
    item: Option<Item>,
    /// `None` reads as 0:00, not moving.
    position: Option<Position>,
    volume: Option<f32>,
    options: Options,
}

/// Where the track is at `now_ms`: the reported position, moved on at its speed while playing.
fn position_at(p: Option<Position>, status: Status, now_ms: u64) -> Duration {
    let Some(p) = p else {
        return Duration::ZERO;
    };
    let moved = if status == Status::Playing {
        let rate = if p.speed > 0.0 { p.speed } else { 1.0 };
        (now_ms.saturating_sub(p.timestamp_ms) as f64 * rate) as u64
    } else {
        0
    };
    Duration::from_millis(p.position_ms + moved)
}

impl Live {
    pub fn apply(&mut self, event: Event, now_ms: u64) {
        match event {
            Event::Auth {
                logged_in,
                is_active,
                device_name,
            } => {
                if !logged_in {
                    *self = Self::default();
                }
                self.auth = Some((logged_in, device_name));
                self.active = is_active;
            }
            Event::Device { is_active } => self.active = is_active,
            Event::State(state) => {
                self.status = state.status;
                self.item = state.item;
                self.position = state.position;
                self.volume = state.volume.or(self.volume);
                if let Some(options) = state.options {
                    self.options = options;
                }
            }
            Event::TrackChanged(item) => {
                self.item = item;
                self.position = Some(Position {
                    position_ms: 0,
                    timestamp_ms: now_ms,
                    speed: 1.0,
                });
            }
            Event::PlaybackChanged(status) => {
                // Anchor the position at the change, so it neither jumps back on a pause nor
                // counts the paused time on a resume.
                let at = position_at(self.position, self.status, now_ms);
                self.position = Some(Position {
                    position_ms: u64::try_from(at.as_millis()).unwrap_or(u64::MAX),
                    timestamp_ms: now_ms,
                    speed: self.position.map_or(1.0, |p| p.speed),
                });
                self.status = status;
            }
            Event::VolumeChanged(volume) => self.volume = Some(volume),
            Event::OptionsChanged(options) => self.options = options,
            Event::PositionSync(position) => self.position = Some(position),
            Event::CommandResult(_) | Event::Error(_) | Event::Ignored => {}
        }
    }

    /// Whether Soloist said who it is yet (the first `auth_state`).
    pub fn known(&self) -> bool {
        self.auth.is_some()
    }

    pub fn logged_in(&self) -> bool {
        matches!(self.auth, Some((true, _)))
    }

    /// Whether Soloist is the active Spotify Connect device (it plays, not another device).
    pub fn is_active(&self) -> bool {
        self.active
    }

    pub fn status(&self) -> Status {
        self.status
    }

    /// The cover URL of what plays.
    pub fn cover(&self) -> Option<&str> {
        self.item.as_ref()?.cover.as_deref()
    }

    pub fn snapshot(&self, now_ms: u64) -> Snapshot {
        let Some((logged_in, device)) = &self.auth else {
            return Snapshot::not_running();
        };
        if !logged_in {
            return Snapshot::failed(format!(
                "Soloist is not paired: in the Spotify app, pick \u{201c}{device}\u{201d} in the device list"
            ));
        }
        let Some(item) = &self.item else {
            return Snapshot {
                running: true,
                volume: self.volume,
                shuffle: self.options.shuffle,
                repeat: self.options.repeat,
                ..Snapshot::default()
            };
        };
        Snapshot {
            running: true,
            title: item.title.clone(),
            artist: item.artist.clone(),
            album: item.album.clone(),
            album_artist: item.album_artist.clone(),
            uri: (!item.uri.is_empty()).then(|| item.uri.clone()),
            playback: match self.status {
                Status::Playing | Status::Buffering => Playback::Playing,
                Status::Paused => Playback::Paused,
                Status::Idle => Playback::Stopped,
            },
            position: position_at(self.position, self.status, now_ms).min(item.length),
            length: item.length,
            volume: self.volume,
            shuffle: self.options.shuffle,
            repeat: self.options.repeat,
            ..Snapshot::default()
        }
    }
}

#[cfg(test)]
mod tests;
