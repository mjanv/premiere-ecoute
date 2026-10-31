//! Soloist's local WebSocket API: JSON text frames, read into `Event`s and written from the
//! command builders below. Reference:
//! https://developer.spotify.com/documentation/soloist/reference/websocket-api
//!
//! Unknown events and unknown enum values are ignored, never errors: Soloist ships often.

use crate::player::Repeat;
use serde_json::{Map, Value, json};
use std::time::Duration;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Status {
    #[default]
    Idle,
    Playing,
    Paused,
    Buffering,
}

/// `position_ms` was the position at `timestamp_ms` (Unix epoch ms, Soloist's wall clock), moving
/// at `speed` (0.0 when it does not advance).
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Position {
    pub position_ms: u64,
    pub timestamp_ms: u64,
    pub speed: f64,
}

#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Options {
    pub shuffle: Option<bool>,
    pub repeat: Option<Repeat>,
}

/// What plays, from Soloist's entity shape.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Item {
    pub uri: String,
    pub title: String,
    /// Every creator, comma separated, as the media session shows them.
    pub artist: String,
    pub album: String,
    pub album_artist: String,
    pub length: Duration,
    /// URL of the cover to show.
    pub cover: Option<String>,
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct State {
    pub status: Status,
    pub item: Option<Item>,
    pub position: Option<Position>,
    /// 0.0..=1.0
    pub volume: Option<f32>,
    pub options: Option<Options>,
}

#[derive(Clone, Debug, PartialEq)]
pub enum Event {
    Auth {
        logged_in: bool,
        /// Whether Soloist is the active Spotify Connect device.
        is_active: bool,
        device_name: String,
    },
    Device {
        is_active: bool,
    },
    State(State),
    TrackChanged(Option<Item>),
    PlaybackChanged(Status),
    VolumeChanged(f32),
    OptionsChanged(Options),
    PositionSync(Position),
    /// A control command was dispatched (not yet applied: its effect comes as events).
    CommandResult(String),
    /// Soloist refused the last command.
    Error(String),
    Ignored,
}

pub fn parse(text: &str) -> Result<Event, String> {
    let value: Value = serde_json::from_str(text).map_err(|e| e.to_string())?;
    let obj = value.as_object().ok_or("expected a JSON object")?;
    let kind = obj
        .get("type")
        .and_then(Value::as_str)
        .ok_or("missing type")?;
    Ok(match kind {
        "auth_state" => Event::Auth {
            logged_in: obj.get("logged_in").and_then(Value::as_bool) == Some(true),
            is_active: obj.get("is_active").and_then(Value::as_bool) == Some(true),
            device_name: string(obj.get("device_name")),
        },
        "playback_state" => Event::State(State {
            status: status(obj.get("status")),
            item: obj.get("item").and_then(item),
            position: obj.get("position").and_then(position),
            volume: obj.get("volume").and_then(volume),
            options: obj.get("options").map(options),
        }),
        "device_changed" => Event::Device {
            is_active: obj.get("is_active").and_then(Value::as_bool) == Some(true),
        },
        "track_changed" => Event::TrackChanged(obj.get("item").and_then(item)),
        "playback_changed" => Event::PlaybackChanged(status(obj.get("status"))),
        "volume_changed" => match obj.get("volume").and_then(volume) {
            Some(v) => Event::VolumeChanged(v),
            None => Event::Ignored,
        },
        "options_changed" => {
            Event::OptionsChanged(obj.get("options").map(options).unwrap_or_default())
        }
        "position_sync" => match obj.get("position").and_then(position) {
            Some(p) => Event::PositionSync(p),
            None => Event::Ignored,
        },
        "command_result" => Event::CommandResult(string(obj.get("command"))),
        "error" => Event::Error(string(obj.get("message"))),
        _ => Event::Ignored,
    })
}

fn string(v: Option<&Value>) -> String {
    v.and_then(Value::as_str).unwrap_or_default().to_string()
}

fn status(v: Option<&Value>) -> Status {
    match v.and_then(Value::as_str) {
        Some("playing") => Status::Playing,
        Some("paused") => Status::Paused,
        Some("buffering") => Status::Buffering,
        _ => Status::Idle,
    }
}

fn volume(v: &Value) -> Option<f32> {
    v.as_f64().map(|v| (v / 100.0).clamp(0.0, 1.0) as f32)
}

fn position(v: &Value) -> Option<Position> {
    let ms = |key| {
        v.get(key)
            .and_then(Value::as_f64)
            .map(|n| n.max(0.0) as u64)
    };
    Some(Position {
        position_ms: ms("position_ms")?,
        timestamp_ms: ms("timestamp_ms")?,
        speed: v.get("speed").and_then(Value::as_f64).unwrap_or(0.0),
    })
}

fn options(v: &Value) -> Options {
    Options {
        shuffle: v.get("shuffle").and_then(Value::as_bool),
        repeat: match v.get("repeat").and_then(Value::as_str) {
            Some("off") => Some(Repeat::None),
            Some("context") => Some(Repeat::List),
            Some("track") => Some(Repeat::Track),
            _ => None,
        },
    }
}

fn name(entity: &Value) -> String {
    string(entity.pointer("/decorations/identity/name"))
}

fn creators(entity: &Value) -> Vec<String> {
    entity
        .pointer("/decorations/creators")
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|c| c.get("entity"))
        .map(name)
        .filter(|n| !n.is_empty())
        .collect()
}

/// Covers by preference: big enough for the window, not wastefully big.
const COVER_SIZES: [&str; 4] = ["large", "default", "xlarge", "small"];

fn cover(entity: &Value) -> Option<String> {
    let covers = entity
        .pointer("/decorations/visual_identity/cover")?
        .as_array()?;
    let url_of = |c: &Value| c.get("url").and_then(Value::as_str).map(str::to_string);
    COVER_SIZES
        .iter()
        .find_map(|size| {
            covers
                .iter()
                .find(|c| c.get("size").and_then(Value::as_str) == Some(size))
                .and_then(url_of)
        })
        .or_else(|| covers.iter().find_map(url_of))
}

/// `None` for the empty entity Soloist sends when nothing is loaded.
fn item(entity: &Value) -> Option<Item> {
    let uri = string(entity.get("uri"));
    let title = name(entity);
    if uri.is_empty() && title.is_empty() {
        return None;
    }
    let parent = entity.pointer("/decorations/parent/entity");
    Some(Item {
        uri,
        title,
        artist: creators(entity).join(", "),
        album: parent.map(name).unwrap_or_default(),
        album_artist: parent
            .and_then(|p| creators(p).into_iter().next())
            .unwrap_or_default(),
        length: Duration::from_millis(
            entity
                .pointer("/decorations/playback/duration_ms")
                .and_then(Value::as_f64)
                .map_or(0, |n| n.max(0.0) as u64),
        ),
        cover: cover(entity),
    })
}

fn command(name: &str, args: Value) -> String {
    let mut obj = Map::new();
    obj.insert("type".into(), json!("command"));
    obj.insert("command".into(), json!(name));
    if let Value::Object(args) = args {
        obj.extend(args);
    }
    Value::Object(obj).to_string()
}

/// A command without arguments: `pause`, `skip_next`, `skip_prev`, `get_state`, `activate`...
pub fn simple(name: &str) -> String {
    command(name, Value::Null)
}

/// Resumes, or plays `uri` (a track, album, playlist or episode).
pub fn play(uri: Option<&str>) -> String {
    match uri {
        Some(uri) => command("play", json!({"uri": uri})),
        None => simple("play"),
    }
}

pub fn seek(to: Duration) -> String {
    command(
        "seek",
        json!({"position_ms": u64::try_from(to.as_millis()).unwrap_or(u64::MAX)}),
    )
}

/// `volume` is 0.0..=1.0; Soloist counts 0..=100.
pub fn set_volume(volume: f32) -> String {
    let v = if volume.is_nan() { 0.0 } else { volume };
    command(
        "set_volume",
        json!({"volume": (v.clamp(0.0, 1.0) * 100.0).round() as u32}),
    )
}

pub fn set_shuffle(on: bool) -> String {
    command("set_shuffle", json!({"enabled": on}))
}

/// Soloist sets a repeat mode with two commands, in this order.
pub fn set_repeat(repeat: Repeat) -> [String; 2] {
    let set = |name, on: bool| command(name, json!({"enabled": on}));
    match repeat {
        Repeat::None => [
            set("set_repeat_track", false),
            set("set_repeat_context", false),
        ],
        Repeat::List => [
            set("set_repeat_track", false),
            set("set_repeat_context", true),
        ],
        Repeat::Track => [
            set("set_repeat_context", false),
            set("set_repeat_track", true),
        ],
    }
}

#[cfg(test)]
mod tests;
