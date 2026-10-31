//! The Soloist window: a settings dialog, one row per thing Soloist needs (the API key, the
//! program, the pairing), each with its value and its action. Opened from the gear next to the
//! player menu when Soloist is chosen, or when Soloist is chosen without a key. It keeps a neutral
//! palette: it is a settings dialog, not the player. `model` decides what it says (pure, tested);
//! `render` only draws it.

use super::settings::{Line, frame, line, row, value};
use super::{NowPlaying, Palette, close_button, col, link, primary};
use crate::light::Light;
use crate::soloist::Health;
use crate::soloist::settings::Choice;
use crate::status::CheckState;
use gpui_kit::component::input::{Input, InputEvent, InputState};
use gpui_kit::prelude::FluentBuilder as _;
use gpui_kit::*;
use std::time::Duration;

/// Where Spotify publishes Soloist and explains how to create a key.
const DOWNLOAD_PAGE: &str = "https://developer.spotify.com/documentation/soloist";
const REPAINT: Duration = Duration::from_millis(500);
/// A build this close to its end is worth a warning: it has to be replaced by hand.
const EXPIRY_WARNING_DAYS: u32 = 14;

/// Everything the window says depends on.
#[derive(Clone, Copy, Debug)]
pub struct Setup {
    pub choice: Choice,
    pub has_key: bool,
    /// `soloist.exe` is in the Soloist folder.
    pub exe: bool,
    pub health: Health,
    /// Days before the build stops running, when Soloist said so at its last start.
    pub days_left: Option<u32>,
}

pub struct Model {
    /// The pill at the top: its colour and its word.
    pub status: (Light, &'static str),
    pub key: Line,
    pub program: Line,
    pub pairing: Line,
}

pub fn model(s: &Setup) -> Model {
    let in_use = s.choice == Choice::Soloist && s.has_key;
    let key = if s.has_key {
        line(CheckState::Ok, "Saved", None)
    } else {
        line(
            CheckState::Bad,
            "Missing",
            Some("Create one in the Spotify for Developers dashboard"),
        )
    };
    let program = if in_use && s.health == Health::Expired {
        line(CheckState::Bad, "Expired", Some("Download a new build"))
    } else if !s.exe {
        line(
            CheckState::Bad,
            "Not found",
            Some("Put soloist.exe in the Soloist folder"),
        )
    } else {
        let note = s
            .days_left
            .map(|d| format!("Build expires in {d} day{}", if d == 1 { "" } else { "s" }));
        let state = match s.days_left {
            Some(d) if d < EXPIRY_WARNING_DAYS => CheckState::Wait,
            _ => CheckState::Ok,
        };
        line(state, "soloist.exe", note.as_deref())
    };
    let pairing = match (in_use, s.health) {
        (false, _) => line(CheckState::Off, "Not in use", None),
        (true, Health::Ready) => line(CheckState::Ok, "Paired as Premiere Ecoute", None),
        (true, Health::NotPaired) => line(
            CheckState::Wait,
            "Not paired",
            Some("In Spotify, pick Premiere Ecoute in the device list"),
        ),
        (true, Health::Starting) => line(CheckState::Wait, "Starting", None),
        (true, Health::Stopped) => line(CheckState::Bad, "Stopped", Some("Starting again")),
        (true, Health::Expired) => line(CheckState::Off, "Not running", None),
    };
    let status = if !s.has_key || !s.exe {
        (Light::Amber, "Set up")
    } else if !in_use {
        (Light::Grey, "Not in use")
    } else {
        match s.health {
            Health::Ready => (Light::Green, "Ready"),
            Health::NotPaired => (Light::Amber, "Not paired"),
            Health::Starting => (Light::Amber, "Starting"),
            Health::Stopped => (Light::Red, "Stopped"),
            Health::Expired => (Light::Red, "Expired"),
        }
    };
    Model {
        status,
        key,
        program,
        pairing,
    }
}

pub struct SoloistPanel {
    main: WeakEntity<NowPlaying>,
    key_input: Entity<InputState>,
    /// The key row shows the field instead of "Saved".
    replacing: bool,
    /// The last action's outcome: `Err` is shown in the warning colour.
    outcome: Option<Result<&'static str, String>>,
}

impl SoloistPanel {
    pub fn new(window: &mut Window, cx: &mut Context<Self>, main: WeakEntity<NowPlaying>) -> Self {
        let key_input = cx.new(|cx| {
            InputState::new(window, cx)
                .placeholder("Paste your API key")
                .masked(true)
        });
        cx.subscribe_in(
            &key_input,
            window,
            |this, _, event: &InputEvent, window, cx| {
                if matches!(event, InputEvent::PressEnter { .. }) {
                    this.save_key(window, cx);
                }
            },
        )
        .detach();
        // What Soloist reports changes on its own: repaint while the window is open.
        cx.spawn(async move |this, cx| {
            loop {
                cx.background_executor().timer(REPAINT).await;
                if this.update(cx, |_, cx| cx.notify()).is_err() {
                    break;
                }
            }
        })
        .detach();
        Self {
            main,
            key_input,
            replacing: false,
            outcome: None,
        }
    }

    fn save_key(&mut self, window: &mut Window, cx: &mut Context<Self>) {
        let text = self.key_input.read(cx).value();
        let saved = self
            .main
            .update(cx, |main, cx| main.save_soloist_key(&text, cx))
            .unwrap_or_else(|_| Err("The player window is closed".into()));
        if saved.is_ok() {
            self.replacing = false;
            self.key_input
                .update(cx, |input, cx| input.set_value("", window, cx));
        }
        self.outcome = Some(saved.map(|()| "Key saved, Soloist plays the music"));
        cx.notify();
    }

    fn forget_key(&mut self, cx: &mut Context<Self>) {
        let forgotten = self
            .main
            .update(cx, |main, cx| main.forget_soloist(cx))
            .unwrap_or_else(|_| Err("The player window is closed".into()));
        self.outcome = Some(forgotten.map(|()| "Key forgotten, Spotify plays the music"));
        cx.notify();
    }

    fn open_folder(&mut self, cx: &mut Context<Self>) {
        if let Err(message) = super::open_soloist_folder() {
            self.outcome = Some(Err(message));
            cx.notify();
        }
    }

    fn open_download_page(&mut self, cx: &mut Context<Self>) {
        if let Err(message) = super::open_web_page(DOWNLOAD_PAGE) {
            self.outcome = Some(Err(message));
            cx.notify();
        }
    }
}

/// Whether `soloist.exe` is there, and the days left its last start reported.
#[cfg(windows)]
fn program() -> (bool, Option<u32>) {
    let Some(home) = crate::soloist::process::home() else {
        return (false, None);
    };
    let days = std::fs::read_to_string(home.join(crate::soloist::daemon::LOG_FILE))
        .ok()
        .and_then(|log| crate::soloist::daemon::days_left(&log));
    (home.join("soloist.exe").is_file(), days)
}

#[cfg(not(windows))]
fn program() -> (bool, Option<u32>) {
    (false, None)
}

impl Render for SoloistPanel {
    fn render(&mut self, _: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let (choice, has_key) = self
            .main
            .read_with(cx, |main, _| (main.choice, main.has_key))
            .unwrap_or((Choice::SpotifyApp, false));
        // Neutral: the same slate whatever the cover.
        let p = Palette::from_tint(None);
        let (exe, days_left) = program();
        let m = model(&Setup {
            choice,
            has_key,
            exe,
            health: crate::soloist::published_health(),
            days_left,
        });
        let editing = !has_key || self.replacing;

        let save = cx.listener(|this, _, window, cx| this.save_key(window, cx));
        let replace = cx.listener(|this, _, _, cx| {
            this.replacing = true;
            this.outcome = None;
            cx.notify();
        });
        let cancel = cx.listener(|this, _, _, cx| {
            this.replacing = false;
            cx.notify();
        });
        let forget = cx.listener(|this, _, _, cx| this.forget_key(cx));
        let folder = cx.listener(|this, _, _, cx| this.open_folder(cx));
        let download = cx.listener(|this, _, _, cx| this.open_download_page(cx));

        let key_value = if editing {
            div()
                .text_size(px(12.))
                .child(Input::new(&self.key_input))
                .into_any_element()
        } else {
            value(&m.key, p)
        };
        let key_action = if editing {
            div()
                .flex()
                .items_center()
                .gap(px(4.))
                .text_size(px(12.))
                .child(primary("save-key", "Save", p).on_click(save))
                .when(has_key, |d| {
                    d.child(close_button("cancel-key", p).on_click(cancel))
                })
                .into_any_element()
        } else {
            div()
                .flex()
                .items_center()
                .gap(px(4.))
                .text_size(px(12.))
                .text_color(col(p.muted))
                .child(link("replace-key", "Replace", p).on_click(replace))
                .child(
                    link("forget-key", "Forget", p)
                        .text_color(col(p.warn))
                        .on_click(forget),
                )
                .into_any_element()
        };
        let folder_action = div()
            .text_size(px(12.))
            .text_color(col(p.muted))
            .child(link("open-folder", "Open folder", p).on_click(folder))
            .into_any_element();

        let outcome = self.outcome.clone().map(|o| match o {
            Ok(text) => div().text_color(col(p.muted)).child(text),
            Err(text) => div().text_color(col(p.warn)).child(text),
        });

        frame(
            "Soloist",
            m.status,
            p,
            div()
                .flex()
                .flex_col()
                .child(row("API key", key_value, Some(key_action), p))
                .child(row("Program", value(&m.program, p), Some(folder_action), p))
                .child(row("Pairing", value(&m.pairing, p), None, p))
                .child(
                    div()
                        .flex()
                        .items_center()
                        .pt(px(10.))
                        .text_size(px(12.))
                        .child(div().flex_1().line_clamp(2).children(outcome))
                        .child(
                            div().text_color(col(p.muted)).child(
                                link("download", "Get Soloist \u{2197}", p).on_click(download),
                            ),
                        ),
                ),
        )
    }
}

#[cfg(test)]
mod tests;
