// Release builds are GUI programs: no console window next to the app.
#![cfg_attr(all(windows, not(debug_assertions)), windows_subsystem = "windows")]

mod artwork;
#[cfg(windows)]
mod capture;
mod ending;
mod fallback;
mod identity;
#[cfg(windows)]
mod instance;
mod light;
mod log;
mod player;
mod remote;
mod remote_status;
mod selector;
#[cfg(windows)]
mod smtc;
mod soloist;
mod start;
mod status;
mod supervise;
#[cfg(windows)]
mod taskbar;
#[cfg(windows)]
mod tray;
mod ui;
mod update;
#[cfg(windows)]
mod volume;
mod waveform;

use gpui_kit::component::TitleBar;
use gpui_kit::*;
use player::Snapshot;
use remote_status::RemoteStatus;
use std::borrow::Cow;
use std::sync::{Arc, Mutex};
use ui::NowPlaying;
use waveform::Scope;

/// Development only, built with `--features dev-tools`: `PLAYER_DEV_PLAY=spotify:track:<id>` plays
/// that track at start, as the backend would command it (`PLAYER_DEV_TRACK=<n>` adds its position
/// in its album, `PLAYER_DEV_DURATION_MS=<ms>` its exact length), and `PLAYER_DEV_SESSION=1` behaves as if the backend said a session is running.
#[cfg(feature = "dev-tools")]
fn dev_tools(commands: &std::sync::mpsc::Sender<player::Request>) {
    if let Ok(uri) = std::env::var("PLAYER_DEV_PLAY") {
        let number = std::env::var("PLAYER_DEV_TRACK")
            .ok()
            .and_then(|n| n.parse::<u32>().ok());
        let duration = std::env::var("PLAYER_DEV_DURATION_MS")
            .ok()
            .and_then(|n| n.parse::<u64>().ok())
            .map(std::time::Duration::from_millis);
        let command = if number.is_some() || duration.is_some() {
            player::Command::PlayTrack {
                uri,
                number,
                duration,
            }
        } else {
            player::Command::PlayUri(uri)
        };
        let _ = commands.send(player::Request::local(command));
    }
    if std::env::var_os("PLAYER_DEV_SESSION").is_some() {
        std::thread::spawn(|| {
            loop {
                player::session_running().store(true, std::sync::atomic::Ordering::Relaxed);
                std::thread::sleep(std::time::Duration::from_millis(300));
            }
        });
    }
}

/// SMTC, or Soloist when the streamer chose it and saved a Soloist API key, falling back to SMTC for good once
/// the Soloist build has expired.
#[cfg(windows)]
fn chosen_backend() -> Box<dyn player::Backend> {
    use soloist::{Soloist, SystemClock, process, settings};
    let key = settings::key(&settings::store());
    let choice = settings::effective(settings::load_choice(), key.is_some());
    match (
        key.filter(|_| choice == settings::Choice::Soloist),
        process::home(),
    ) {
        (Some(key), Some(home)) => {
            log::info("player: Soloist");
            volume::set_source(volume::Source::Soloist);
            Box::new(fallback::Fallback::new(
                Soloist::new(process::ProcessLauncher::new(&home, key), SystemClock),
                || {
                    log::warn("Soloist gave up: back to the Spotify app");
                    volume::set_source(volume::Source::Spotify);
                    smtc::Smtc::default()
                },
            ))
        }
        _ => {
            log::info("player: Spotify app (SMTC)");
            volume::set_source(volume::Source::Spotify);
            Box::new(smtc::Smtc::default())
        }
    }
}

fn main() {
    // Previews never link to the backend, so they cannot steal its one connection.
    #[cfg(windows)]
    if std::env::var_os("PLAYER_UI_PREVIEW").is_none() && !instance::first() {
        return;
    }
    log::init();
    application().with_assets(ui::assets::AppAssets).run(|cx| {
        init(cx);
        cx.text_system()
            .add_fonts(vec![
                Cow::Borrowed(include_bytes!("../assets/fonts/Anton-Regular.ttf").as_slice()),
                Cow::Borrowed(include_bytes!("../assets/fonts/DMMono-Regular.ttf").as_slice()),
                Cow::Borrowed(include_bytes!("../assets/fonts/DMMono-Medium.ttf").as_slice()),
            ])
            .expect("embedded fonts load");

        let shared = Arc::new(Mutex::new(Snapshot::default()));
        let remote = Arc::new(Mutex::new(RemoteStatus::default()));
        let scope = Arc::new(Mutex::new(Scope::default()));
        let (commands, rx) = player::channel();
        #[cfg(feature = "dev-tools")]
        dev_tools(&commands);
        let preview = ui::preview();

        let previewed_link = preview.remote.is_some();
        if let Some(status) = preview.remote {
            *player::lock(&remote) = status;
        }
        let previewing = preview.snapshot.is_some();
        let server_open = preview.server_open;
        let soloist_open = preview.soloist_open;
        if let Some(snapshot) = preview.snapshot {
            *player::lock(&shared) = snapshot;
        }
        // The server is PLAYER_HUB_URL, else the address saved from the window, else the build's default.
        // Previews of a linked state show the build's server in the footer.
        let mut server = previewed_link.then(|| remote::config::DEFAULT_SERVER.to_string());
        let remote_handle = if previewing {
            None
        } else {
            match remote::Settings::configured() {
                Ok(settings) => {
                    server = Some(settings.base_url.clone());
                    update::start(&settings.base_url);
                    Some(remote::start(
                        settings,
                        shared.clone(),
                        commands.clone(),
                        remote.clone(),
                    ))
                }
                Err(message) => {
                    player::lock(&remote).link = remote_status::Link::Failed(message);
                    None
                }
            }
        };
        #[cfg(windows)]
        if !previewing {
            let scope = scope.clone();
            supervise::supervise(
                "audio-capture",
                supervise::Policy::default(),
                |decision, message| {
                    log::warn(format!("audio-capture crashed: {message} ({decision:?})"))
                },
                move || capture::run(scope.clone()),
            );
            let shared = shared.clone();
            supervise::supervise(
                "player-worker",
                supervise::Policy::default(),
                |decision, message| {
                    log::warn(format!("player-worker crashed: {message} ({decision:?})"))
                },
                move || {
                    player::run_with(
                        selector::Selector::new(selector::changed(), chosen_backend),
                        &rx,
                        shared.clone(),
                        ui::POLL,
                        player::session_running(),
                    )
                },
            );
        }
        if previewing {
            ui::fake_sound(scope.clone());
            ui::keep_link_fresh(remote.clone());
        }
        #[cfg(not(windows))]
        {
            drop(rx);
            *player::lock(&shared) = Snapshot::failed("only Windows is supported");
        }

        let options = WindowOptions {
            window_bounds: Some(WindowBounds::Windowed(Bounds::centered(
                None,
                size(px(400.), px(770.)),
                cx,
            ))),
            // Fixed: everything in the window has a fixed height, so a bigger window is only empty space.
            is_resizable: false,
            ..TitleBar::window_options()
        };
        let (main_window, view) = open_window(options, cx, |window, cx| {
            cx.new(|cx| {
                NowPlaying::new(window, cx, shared, remote, scope, commands, remote_handle)
                    .server(server)
            })
        })
        .expect("Failed to open window");
        // The player is its main window: closing it quits, even with the Soloist window open.
        let main_id = main_window.window_id();
        cx.on_window_closed(move |cx, closed| {
            if closed == main_id {
                cx.quit();
            }
        })
        .detach();
        if soloist_open {
            view.update(cx, |view, cx| view.open_soloist_window(cx));
        }
        if server_open {
            view.update(cx, |view, cx| view.open_server_window(cx));
        }
    });
}
