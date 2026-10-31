use super::*;
use crate::player::Repeat;
use crate::soloist::protocol::{Item, Options, Position, State, Status};

fn song(uri: &str, secs: u64) -> Item {
    Item {
        uri: uri.into(),
        title: format!("title {uri}"),
        artist: "Artist".into(),
        album: "Album".into(),
        album_artist: "Album Artist".into(),
        length: Duration::from_secs(secs),
        cover: None,
    }
}

fn logged_in() -> Live {
    let mut live = Live::default();
    live.apply(
        Event::Auth {
            logged_in: true,
            is_active: true,
            device_name: "Premiere Ecoute".into(),
        },
        0,
    );
    live
}

fn playing_at(position_ms: u64, timestamp_ms: u64) -> Event {
    Event::State(State {
        status: Status::Playing,
        item: Some(song("spotify:track:a", 200)),
        position: Some(Position {
            position_ms,
            timestamp_ms,
            speed: 1.0,
        }),
        volume: Some(0.4),
        options: Some(Options {
            shuffle: Some(false),
            repeat: Some(Repeat::None),
        }),
    })
}

#[test]
fn nothing_is_running_until_soloist_says_who_it_is() {
    assert_eq!(Live::default().snapshot(0), Snapshot::not_running());
}

#[test]
fn a_device_that_is_not_paired_tells_how_to_pair_it() {
    let mut live = Live::default();
    live.apply(
        Event::Auth {
            logged_in: false,
            is_active: false,
            device_name: "Premiere Ecoute".into(),
        },
        0,
    );
    let snap = live.snapshot(0);
    assert!(!snap.can_control());
    let error = snap.error.unwrap();
    assert!(error.contains("Premiere Ecoute"), "{error}");
}

#[test]
fn a_full_state_becomes_a_snapshot_with_the_real_uri() {
    let mut live = logged_in();
    live.apply(playing_at(10_000, 1_000), 1_000);
    let snap = live.snapshot(1_000);
    assert!(snap.running);
    assert_eq!(snap.uri.as_deref(), Some("spotify:track:a"));
    assert_eq!(snap.title, "title spotify:track:a");
    assert_eq!(snap.artist, "Artist");
    assert_eq!(snap.album, "Album");
    assert_eq!(snap.album_artist, "Album Artist");
    assert_eq!(snap.playback, Playback::Playing);
    assert_eq!(snap.position, Duration::from_secs(10));
    assert_eq!(snap.length, Duration::from_secs(200));
    assert_eq!(snap.volume, Some(0.4));
    assert_eq!(snap.shuffle, Some(false));
    assert_eq!(snap.repeat, Some(Repeat::None));
    assert_eq!(snap.error, None);
}

#[test]
fn the_position_moves_on_while_playing_and_stops_at_the_end() {
    let mut live = logged_in();
    live.apply(playing_at(10_000, 1_000), 1_000);
    assert_eq!(live.snapshot(3_500).position, Duration::from_millis(12_500));
    assert_eq!(live.snapshot(900_000).position, Duration::from_secs(200));
    // A clock that went back never moves the position back before the reported one.
    assert_eq!(live.snapshot(0).position, Duration::from_secs(10));
}

#[test]
fn the_position_follows_the_speed_soloist_reports() {
    let mut live = logged_in();
    live.apply(playing_at(0, 0), 0);
    live.apply(
        Event::PositionSync(Position {
            position_ms: 1_000,
            timestamp_ms: 1_000,
            speed: 2.0,
        }),
        1_000,
    );
    assert_eq!(live.snapshot(2_000).position, Duration::from_millis(3_000));
}

#[test]
fn a_pause_freezes_the_position_where_it_was() {
    let mut live = logged_in();
    live.apply(playing_at(10_000, 0), 0);
    live.apply(Event::PlaybackChanged(Status::Paused), 5_000);
    let snap = live.snapshot(60_000);
    assert_eq!(snap.playback, Playback::Paused);
    assert_eq!(snap.position, Duration::from_secs(15));
}

#[test]
fn a_resume_moves_on_from_the_frozen_position() {
    let mut live = logged_in();
    live.apply(playing_at(10_000, 0), 0);
    live.apply(Event::PlaybackChanged(Status::Paused), 5_000);
    live.apply(Event::PlaybackChanged(Status::Playing), 60_000);
    assert_eq!(live.snapshot(61_000).position, Duration::from_secs(16));
}

#[test]
fn buffering_counts_as_playing_without_moving_the_position() {
    let mut live = logged_in();
    live.apply(playing_at(10_000, 0), 0);
    live.apply(Event::PlaybackChanged(Status::Buffering), 1_000);
    let snap = live.snapshot(9_000);
    assert_eq!(snap.playback, Playback::Playing);
    assert_eq!(snap.position, Duration::from_secs(11));
}

#[test]
fn a_new_track_starts_at_zero_until_soloist_syncs_the_position() {
    let mut live = logged_in();
    live.apply(playing_at(199_000, 0), 0);
    live.apply(
        Event::TrackChanged(Some(song("spotify:track:b", 100))),
        1_000,
    );
    let snap = live.snapshot(1_000);
    assert_eq!(snap.uri.as_deref(), Some("spotify:track:b"));
    assert_eq!(snap.length, Duration::from_secs(100));
    assert_eq!(snap.position, Duration::ZERO);
    // Still playing: it moves on from the change.
    assert_eq!(live.snapshot(3_000).position, Duration::from_secs(2));
}

#[test]
fn no_item_is_a_running_player_with_nothing_loaded() {
    let mut live = logged_in();
    live.apply(playing_at(0, 0), 0);
    live.apply(Event::TrackChanged(None), 0);
    let snap = live.snapshot(0);
    assert!(snap.running);
    assert_eq!(snap.uri, None);
    assert_eq!(snap.title, "");
    assert_eq!(snap.playback, Playback::Stopped);
}

#[test]
fn volume_and_options_changes_are_kept() {
    let mut live = logged_in();
    live.apply(playing_at(0, 0), 0);
    live.apply(Event::VolumeChanged(0.9), 0);
    live.apply(
        Event::OptionsChanged(Options {
            shuffle: Some(true),
            repeat: Some(Repeat::Track),
        }),
        0,
    );
    let snap = live.snapshot(0);
    assert_eq!(snap.volume, Some(0.9));
    assert_eq!(snap.shuffle, Some(true));
    assert_eq!(snap.repeat, Some(Repeat::Track));
}

#[test]
fn logging_out_forgets_what_played() {
    let mut live = logged_in();
    live.apply(playing_at(0, 0), 0);
    live.apply(
        Event::Auth {
            logged_in: false,
            is_active: false,
            device_name: "Premiere Ecoute".into(),
        },
        0,
    );
    live.apply(
        Event::Auth {
            logged_in: true,
            is_active: true,
            device_name: "Premiere Ecoute".into(),
        },
        0,
    );
    assert_eq!(live.snapshot(0).uri, None);
}

#[test]
fn the_cover_url_of_what_plays_is_exposed() {
    let mut live = logged_in();
    let mut item = song("spotify:track:a", 200);
    item.cover = Some("https://i.scdn.co/x".into());
    live.apply(Event::TrackChanged(Some(item)), 0);
    assert_eq!(live.cover(), Some("https://i.scdn.co/x"));
}

#[test]
fn whether_soloist_is_the_active_device_is_followed() {
    let mut live = Live::default();
    assert!(!live.is_active());
    live.apply(
        Event::Auth {
            logged_in: true,
            is_active: false,
            device_name: "PE".into(),
        },
        0,
    );
    assert!(live.logged_in());
    assert!(!live.is_active());
    live.apply(Event::Device { is_active: true }, 0);
    assert!(live.is_active());
}
