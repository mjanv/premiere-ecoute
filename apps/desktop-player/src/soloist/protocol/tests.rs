use super::*;
use serde_json::{Value, json};

fn track() -> Value {
    json!({
        "uri": "spotify:track:6rqhFgbbKwnb9MLmUQDhG6",
        "entity_type": "track",
        "decorations": {
            "identity": {"name": "Black Swan"},
            "visual_identity": {"cover": [
                {"url": "https://i.scdn.co/small", "size": "small"},
                {"url": "https://i.scdn.co/large", "size": "large"},
                {"url": "https://i.scdn.co/xlarge", "size": "xlarge"}
            ]},
            "parent": {"entity": {
                "uri": "spotify:album:1",
                "entity_type": "album",
                "decorations": {
                    "identity": {"name": "MAP OF THE SOUL : 7"},
                    "creators": [{"entity": {"decorations": {"identity": {"name": "BTS"}}}}]
                }
            }},
            "creators": [
                {"entity": {"uri": "spotify:artist:a", "decorations": {"identity": {"name": "BTS"}}}},
                {"entity": {"decorations": {"identity": {"name": "Guest"}}}}
            ],
            "playback": {"duration_ms": 198_000}
        }
    })
}

fn parsed(v: Value) -> Event {
    parse(&v.to_string()).expect("parses")
}

#[test]
fn reads_a_track_item_with_its_album_artists_and_exact_length() {
    let Event::TrackChanged(Some(item)) = parsed(json!({"type": "track_changed", "item": track()}))
    else {
        panic!("expected a track change")
    };
    assert_eq!(item.uri, "spotify:track:6rqhFgbbKwnb9MLmUQDhG6");
    assert_eq!(item.title, "Black Swan");
    assert_eq!(item.artist, "BTS, Guest");
    assert_eq!(item.album, "MAP OF THE SOUL : 7");
    assert_eq!(item.album_artist, "BTS");
    assert_eq!(item.length, Duration::from_millis(198_000));
    assert_eq!(item.cover.as_deref(), Some("https://i.scdn.co/large"));
}

#[test]
fn an_item_without_a_uri_or_name_is_no_track() {
    let empty = json!({"uri": "", "entity_type": "", "decorations": {}});
    assert_eq!(
        parsed(json!({"type": "track_changed", "item": empty})),
        Event::TrackChanged(None)
    );
    assert_eq!(
        parsed(json!({"type": "track_changed"})),
        Event::TrackChanged(None)
    );
}

#[test]
fn the_cover_falls_back_to_any_size_there_is() {
    let mut item = track();
    item["decorations"]["visual_identity"]["cover"] =
        json!([{"url": "https://i.scdn.co/small", "size": "small"}]);
    let Event::TrackChanged(Some(item)) = parsed(json!({"type": "track_changed", "item": item}))
    else {
        panic!()
    };
    assert_eq!(item.cover.as_deref(), Some("https://i.scdn.co/small"));
}

#[test]
fn reads_the_full_playback_state() {
    let event = parsed(json!({
        "type": "playback_state",
        "status": "playing",
        "item": track(),
        "context": {"uri": "spotify:album:1"},
        "position": {"position_ms": 12_345, "timestamp_ms": 1_000_000, "speed": 1.0},
        "volume": 50,
        "is_active": true,
        "options": {"shuffle": false, "repeat": "context", "playback_speed": 1.0, "modes": {}},
        "available_actions": {"pause": {}}
    }));
    let Event::State(state) = event else {
        panic!("expected a state")
    };
    assert_eq!(state.status, Status::Playing);
    assert_eq!(state.item.unwrap().title, "Black Swan");
    assert_eq!(
        state.position,
        Some(Position {
            position_ms: 12_345,
            timestamp_ms: 1_000_000,
            speed: 1.0
        })
    );
    assert_eq!(state.volume, Some(0.5));
    assert_eq!(
        state.options,
        Some(Options {
            shuffle: Some(false),
            repeat: Some(Repeat::List)
        })
    );
}

#[test]
fn reads_the_small_events() {
    assert_eq!(
        parsed(
            json!({"type": "auth_state", "logged_in": true, "is_active": false, "device_name": "PE"})
        ),
        Event::Auth {
            logged_in: true,
            is_active: false,
            device_name: "PE".into()
        }
    );
    assert_eq!(
        parsed(json!({"type": "device_changed", "is_active": true, "device_name": "PE"})),
        Event::Device { is_active: true }
    );
    assert_eq!(
        parsed(json!({"type": "playback_changed", "status": "paused"})),
        Event::PlaybackChanged(Status::Paused)
    );
    assert_eq!(
        parsed(json!({"type": "playback_changed", "status": "buffering"})),
        Event::PlaybackChanged(Status::Buffering)
    );
    assert_eq!(
        parsed(json!({"type": "volume_changed", "volume": 25})),
        Event::VolumeChanged(0.25)
    );
    assert_eq!(
        parsed(
            json!({"type": "position_sync", "position": {"position_ms": 10, "timestamp_ms": 20, "speed": 0.0}})
        ),
        Event::PositionSync(Position {
            position_ms: 10,
            timestamp_ms: 20,
            speed: 0.0
        })
    );
    assert_eq!(
        parsed(json!({"type": "options_changed", "options": {"shuffle": true, "repeat": "track"}})),
        Event::OptionsChanged(Options {
            shuffle: Some(true),
            repeat: Some(Repeat::Track)
        })
    );
    assert_eq!(
        parsed(json!({"type": "command_result", "command": "pause"})),
        Event::CommandResult("pause".into())
    );
    assert_eq!(
        parsed(json!({"type": "error", "message": "bad uri"})),
        Event::Error("bad uri".into())
    );
}

#[test]
fn unknown_events_and_values_are_ignored_not_errors() {
    assert_eq!(
        parsed(json!({"type": "queue_changed", "previous": [], "upcoming": []})),
        Event::Ignored
    );
    assert_eq!(parsed(json!({"type": "something_new"})), Event::Ignored);
    assert_eq!(
        parsed(json!({"type": "playback_changed", "status": "warp"})),
        Event::PlaybackChanged(Status::Idle)
    );
    assert_eq!(
        parsed(json!({"type": "options_changed", "options": {"repeat": 3}})),
        Event::OptionsChanged(Options::default())
    );
}

#[test]
fn malformed_frames_are_errors() {
    assert!(parse("not json").is_err());
    assert!(parse("[1, 2]").is_err());
    assert!(parse(r#"{"no_type": 1}"#).is_err());
}

fn sent(s: &str) -> Value {
    serde_json::from_str(s).unwrap()
}

#[test]
fn builds_commands_in_the_documented_envelope() {
    assert_eq!(
        sent(&play(Some("spotify:track:x"))),
        json!({"type": "command", "command": "play", "uri": "spotify:track:x"})
    );
    assert_eq!(
        sent(&play(None)),
        json!({"type": "command", "command": "play"})
    );
    assert_eq!(
        sent(&simple("pause")),
        json!({"type": "command", "command": "pause"})
    );
    assert_eq!(
        sent(&seek(Duration::from_millis(1_500))),
        json!({"type": "command", "command": "seek", "position_ms": 1_500})
    );
    assert_eq!(
        sent(&set_shuffle(true)),
        json!({"type": "command", "command": "set_shuffle", "enabled": true})
    );
}

#[test]
fn volume_is_sent_on_soloists_0_to_100_scale() {
    assert_eq!(
        sent(&set_volume(0.5)),
        json!({"type": "command", "command": "set_volume", "volume": 50})
    );
    assert_eq!(sent(&set_volume(1.7))["volume"], json!(100));
    assert_eq!(sent(&set_volume(-0.2))["volume"], json!(0));
    assert_eq!(sent(&set_volume(f32::NAN))["volume"], json!(0));
}

#[test]
fn a_repeat_mode_is_two_commands_in_the_documented_order() {
    let pair = |r| set_repeat(r).map(|c| sent(&c));
    let cmd =
        |name: &str, enabled: bool| json!({"type": "command", "command": name, "enabled": enabled});
    assert_eq!(
        pair(Repeat::None),
        [
            cmd("set_repeat_track", false),
            cmd("set_repeat_context", false)
        ]
    );
    assert_eq!(
        pair(Repeat::List),
        [
            cmd("set_repeat_track", false),
            cmd("set_repeat_context", true)
        ]
    );
    assert_eq!(
        pair(Repeat::Track),
        [
            cmd("set_repeat_context", false),
            cmd("set_repeat_track", true)
        ]
    );
}
