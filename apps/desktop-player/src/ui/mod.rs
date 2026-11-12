//! The window: cover-tinted palette, poster title, a minute ruler, transport, and the link strip.

pub mod assets;
pub mod palette;
pub mod ruler;
mod server;
mod settings;
mod soloist;

use crate::artwork::{self, Artwork};
use crate::light::Light;
use crate::player::{self, Command, Request, Snapshot, format_time, lock};
use crate::remote;
use crate::remote_status::{Link, RemoteStatus, SessionInfo, SessionState};
use crate::soloist::settings::Choice;
use crate::status::{self, Check, CheckState, SessionView, Verdict};
use crate::waveform::Scope;
use gpui::prelude::FluentBuilder;
use gpui_kit::component::button::{Button, ButtonVariants};
use gpui_kit::component::menu::{DropdownMenu, PopupMenuItem};
use gpui_kit::component::slider::{Slider, SliderEvent, SliderState};
use gpui_kit::component::theme::ThemeTokens;
use gpui_kit::component::{Theme, TitleBar};
use gpui_kit::*;
use palette::{Palette, Rgb};
use ruler::{TickKind, ticks};
use std::sync::mpsc::Sender;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

pub const POLL: Duration = Duration::from_millis(750);
/// Repaint interval while the waveform moves.
const SMOOTH: Duration = Duration::from_millis(33);
/// Points of the line across the box.
const TRACE_POINTS: usize = 200;
/// After the user moves the slider, ignore polled volume for this long so the thumb doesn't jump back.
const VOLUME_HOLD: Duration = Duration::from_millis(1500);

const DISPLAY: &str = "Anton";
const MONO: &str = "DM Mono";

fn col(c: Rgb) -> Hsla {
    rgb(c.hex()).into()
}

pub struct NowPlaying {
    shared: Arc<Mutex<Snapshot>>,
    remote: Arc<Mutex<RemoteStatus>>,
    scope: Arc<Mutex<Scope>>,
    commands: Sender<Request>,
    remote_handle: Option<remote::Handle>,
    /// The server the link talks to; `None` when the player runs on its own.
    server: Option<String>,
    /// The Server window, while it is open.
    server_window: Option<AnyWindowHandle>,
    /// The Soloist window, while it is open.
    soloist_window: Option<AnyWindowHandle>,
    /// What plays the music.
    choice: Choice,
    /// A Soloist API key is saved.
    has_key: bool,
    soloist_error: Option<String>,
    volume: Entity<SliderState>,
    volume_touched: Option<Instant>,
    cover: Option<(u64, Arc<Image>)>,
    palette: Option<Palette>,
    #[cfg(windows)]
    badge: Option<crate::taskbar::Badge>,
    #[cfg(windows)]
    tray: Option<crate::tray::Tray>,
    _volume_sub: Subscription,
}

impl NowPlaying {
    pub fn server(mut self, server: Option<String>) -> Self {
        self.server = server;
        self
    }

    pub fn new(
        window: &mut Window,
        cx: &mut Context<Self>,
        shared: Arc<Mutex<Snapshot>>,
        remote: Arc<Mutex<RemoteStatus>>,
        scope: Arc<Mutex<Scope>>,
        commands: Sender<Request>,
        remote_handle: Option<remote::Handle>,
    ) -> Self {
        // Repaint calmly, and smoothly (about 30 times a second) while sound is scrolling by.
        let (watched_snapshot, watched_scope) = (shared.clone(), scope.clone());
        let (light_snapshot, light_remote) = (shared.clone(), remote.clone());
        cx.spawn(async move |this, cx| {
            loop {
                let busy = lock(&watched_snapshot).playback == player::Playback::Playing
                    && lock(&watched_scope).is_live(Instant::now());
                cx.background_executor()
                    .timer(if busy { SMOOTH } else { POLL / 3 })
                    .await;
                // The light is set here, not in `render`: a minimized window may not repaint.
                let light = Light::of(&lock(&light_snapshot), &lock(&light_remote), Instant::now());
                let updated = this.update(cx, |this, cx| {
                    // An update's installer is running and needs the exe.
                    if crate::update::quit_requested() {
                        cx.quit();
                    }
                    #[cfg(windows)]
                    {
                        if let Some(badge) = this.badge.as_mut() {
                            badge.show(light);
                        }
                        if let Some(tray) = this.tray.as_mut() {
                            tray.set_light(light);
                            if tray.poll().is_some() {
                                cx.quit();
                            }
                        }
                    }
                    #[cfg(not(windows))]
                    let _ = (this, light);
                    cx.notify()
                });
                if updated.is_err() {
                    break;
                }
            }
        })
        .detach();

        let volume = cx.new(|_| SliderState::new().min(0.0).max(1.0).step(0.01));
        let _volume_sub = cx.subscribe(&volume, |this, _, event: &SliderEvent, _| {
            let SliderEvent::Change(value) = event else {
                return;
            };
            this.volume_touched = Some(Instant::now());
            let _ = this
                .commands
                .send(Request::local(Command::SetVolume(value.end())));
        });

        Self {
            shared,
            remote,
            scope,
            commands,
            remote_handle,
            server: None,
            server_window: None,
            soloist_window: None,
            choice: saved_choice(),
            has_key: soloist_saved(),
            soloist_error: None,
            volume,
            volume_touched: None,
            cover: None,
            palette: None,
            #[cfg(windows)]
            badge: crate::taskbar::Badge::for_window(window),
            #[cfg(windows)]
            tray: crate::taskbar::hwnd_of(window).and_then(crate::tray::Tray::start),
            _volume_sub,
        }
    }

    /// Links to the server at `text`, saved for the next start; replaces the current link.
    pub(super) fn connect_to(&mut self, text: &str, cx: &mut Context<Self>) -> Result<(), String> {
        let settings = remote::Settings::parse(text.trim())?;
        remote::config::save(&settings.base_url)?;
        if let Some(handle) = self.remote_handle.take() {
            handle.stop();
        }
        *lock(&self.remote) = RemoteStatus::default();
        self.server = Some(settings.base_url.clone());
        self.remote_handle = Some(remote::start(
            settings,
            self.shared.clone(),
            self.commands.clone(),
            self.remote.clone(),
        ));
        cx.notify();
        Ok(())
    }

    /// Stops the link and forgets the saved address: the player runs on its own. The credential
    /// of the server is kept, so coming back to it needs no new sign-in.
    pub(super) fn disconnect(&mut self, cx: &mut Context<Self>) {
        if let Some(handle) = self.remote_handle.take() {
            handle.stop();
        }
        if let Err(message) = remote::config::forget() {
            crate::log::warn(message);
        }
        *lock(&self.remote) = RemoteStatus::default();
        self.server = None;
        cx.notify();
    }

    pub(super) fn sign_in(&mut self, _: &mut Context<Self>) {
        if let Some(handle) = &self.remote_handle {
            handle.sign_in();
        }
    }

    pub(super) fn sign_out(&mut self, _: &mut Context<Self>) {
        if let Some(handle) = &self.remote_handle {
            handle.sign_out();
        }
    }

    pub(super) fn cancel_sign_in(&mut self, _: &mut Context<Self>) {
        if let Some(handle) = &self.remote_handle {
            handle.cancel_sign_in();
        }
    }

    /// Picks what plays the music. Soloist without a key opens the Soloist window for the key.
    fn choose(&mut self, choice: Choice, cx: &mut Context<Self>) {
        self.soloist_error = None;
        if choice == Choice::Soloist && !self.has_key {
            self.open_soloist_window(cx);
        } else {
            match save_choice(choice) {
                Ok(()) => self.choice = choice,
                Err(message) => self.soloist_error = Some(message),
            }
        }
        cx.notify();
    }

    /// Saves a Soloist API key and switches to Soloist at once.
    pub(super) fn save_soloist_key(
        &mut self,
        text: &str,
        cx: &mut Context<Self>,
    ) -> Result<(), String> {
        save_soloist_key(text).and_then(|()| save_choice(Choice::Soloist))?;
        self.has_key = true;
        self.choice = Choice::Soloist;
        self.soloist_error = None;
        cx.notify();
        Ok(())
    }

    /// Forgets the key: back to Spotify.
    pub(super) fn forget_soloist(&mut self, cx: &mut Context<Self>) -> Result<(), String> {
        forget_soloist_key().and_then(|()| save_choice(Choice::SpotifyApp))?;
        self.has_key = false;
        self.choice = Choice::SpotifyApp;
        cx.notify();
        Ok(())
    }

    /// Brings the Soloist window to the front, opening it if needed.
    pub fn open_soloist_window(&mut self, cx: &mut Context<Self>) {
        let options = settings::window_options("Soloist", 400., 300., cx);
        self.open_panel(
            cx,
            options,
            |this| &mut this.soloist_window,
            soloist::SoloistPanel::new,
        );
    }

    /// Brings the Server window to the front, opening it if needed.
    pub fn open_server_window(&mut self, cx: &mut Context<Self>) {
        let options = settings::window_options("Server", 440., 250., cx);
        self.open_panel(
            cx,
            options,
            |this| &mut this.server_window,
            server::ServerPanel::new,
        );
    }

    /// Brings the window kept in `slot` to the front, or opens it with `build`.
    fn open_panel<V: Render + 'static>(
        &mut self,
        cx: &mut Context<Self>,
        options: WindowOptions,
        slot: fn(&mut Self) -> &mut Option<AnyWindowHandle>,
        build: fn(&mut Window, &mut Context<V>, WeakEntity<Self>) -> V,
    ) {
        if let Some(handle) = *slot(self)
            && handle
                .update(cx, |_, window, _| window.activate_window())
                .is_ok()
        {
            return;
        }
        let main = cx.entity().downgrade();
        // Opened once this update is over: the new window reads this view as soon as it draws.
        cx.defer(move |cx| {
            let panel = main.clone();
            let opened = open_window(options, cx, move |window, cx| {
                cx.new(|cx| build(window, cx, panel))
            });
            let _ = main.update(cx, |this, cx| {
                match opened {
                    Ok((handle, _)) => *slot(this) = Some(handle),
                    Err(e) => crate::log::warn(format!("cannot open a settings window: {e}")),
                }
                cx.notify();
            });
        });
    }

    /// Pushes the palette into the component theme so sliders and inputs match the cover.
    fn apply_theme(&mut self, p: Palette, cx: &mut Context<Self>) {
        if self.palette == Some(p) {
            return;
        }
        self.palette = Some(p);
        let t = Theme::global_mut(cx);
        t.colors.background = col(p.bg);
        t.colors.foreground = col(p.ink);
        t.colors.muted_foreground = col(p.muted);
        t.colors.primary = col(p.accent);
        t.colors.primary_foreground = col(p.on_accent);
        t.colors.secondary = col(p.surface);
        t.colors.input = col(p.muted).opacity(0.35);
        t.colors.border = col(p.muted).opacity(0.35);
        t.colors.ring = col(p.accent);
        t.colors.caret = col(p.accent);
        t.colors.selection = col(p.accent).opacity(0.3);
        t.colors.slider_bar = col(p.accent);
        t.colors.slider_thumb = col(p.ink);
        t.colors.title_bar = col(p.bg);
        t.colors.title_bar_border = col(p.bg);
        // The footer's player menu: a ghost button and its popup.
        t.colors.secondary_foreground = col(p.muted);
        t.colors.secondary_hover = col(p.surface);
        t.colors.secondary_active = col(p.surface);
        t.colors.accent = col(p.surface);
        t.colors.accent_foreground = col(p.ink);
        t.colors.popover = col(p.bg);
        t.colors.popover_foreground = col(p.ink);
        t.colors.list_hover = col(p.surface);
        t.colors.list_active = col(p.surface);
        // Components read the tokens, derived from the colours only when the theme is created.
        t.tokens = ThemeTokens::from(&t.colors);
    }

    fn cover_image(&mut self, art: Option<&Artwork>) -> Option<Arc<Image>> {
        let art = art?;
        if self.cover.as_ref().map(|(id, _)| *id) != Some(art.id) {
            let format = match artwork::sniff(&art.bytes)? {
                artwork::Format::Png => ImageFormat::Png,
                artwork::Format::Jpeg => ImageFormat::Jpeg,
            };
            self.cover = Some((
                art.id,
                Arc::new(Image::from_bytes(format, art.bytes.to_vec())),
            ));
        }
        self.cover.as_ref().map(|(_, image)| image.clone())
    }

    fn follow_volume(&mut self, snap: &Snapshot, window: &mut Window, cx: &mut Context<Self>) {
        let held = self
            .volume_touched
            .is_some_and(|t| t.elapsed() < VOLUME_HOLD);
        if let (false, Some(v)) = (held, snap.volume)
            && (self.volume.read(cx).value().end() - v).abs() > 0.005
        {
            self.volume.update(cx, |s, cx| s.set_value(v, window, cx));
        }
    }
}

/// How a round transport button looks.
struct Control {
    id: &'static str,
    icon: &'static str,
    size: f32,
    glyph: f32,
    fg: Hsla,
    fill: Option<Hsla>,
    hover: Hsla,
    /// Horizontal shift of the glyph, to look optically centred.
    nudge: f32,
}

fn control(spec: Control, enabled: bool) -> Stateful<Div> {
    let Control {
        id,
        icon,
        size,
        glyph,
        fg,
        fill,
        hover,
        nudge,
    } = spec;
    div()
        .id(id)
        .flex()
        .flex_none()
        .items_center()
        .justify_center()
        .size(px(size))
        .rounded_full()
        .when_some(fill, |d, f| d.bg(f))
        .when(enabled, |d| d.cursor_pointer().hover(move |s| s.bg(hover)))
        .when(!enabled, |d| d.opacity(0.35))
        .child(
            svg()
                .path(icon)
                .size(px(glyph))
                .ml(px(nudge))
                .text_color(fg),
        )
}

/// Colour of a checklist row's state: the same green, amber and red as the status light, so the
/// window and the taskbar badge say the same thing. They do not come from the cover: a green
/// cover must never look like a green light.
fn state_color(state: CheckState, off: Hsla) -> Hsla {
    match state {
        CheckState::Ok => status_color(Light::Green),
        CheckState::Wait => status_color(Light::Amber),
        CheckState::Bad => status_color(Light::Red),
        CheckState::Off => off,
    }
}

fn status_color(light: Light) -> Hsla {
    let [r, g, b] = light.rgb();
    rgb(((r as u32) << 16) | ((g as u32) << 8) | b as u32).into()
}

/// The big verdict: a beacon in the light's colour, the headline, and the first thing to fix.
fn verdict_view(verdict: &Verdict, muted: Hsla) -> Div {
    let color = status_color(verdict.light);
    div()
        .flex()
        .items_center()
        .gap(px(16.))
        .child(
            div()
                .flex()
                .flex_none()
                .items_center()
                .justify_center()
                .size(px(44.))
                .rounded_full()
                .bg(color.opacity(0.2))
                .child(div().size(px(22.)).rounded_full().bg(color)),
        )
        .child(
            div()
                .flex()
                .flex_col()
                .flex_1()
                .min_w_0()
                .gap(px(4.))
                .child(
                    div()
                        .font_family(DISPLAY)
                        .text_size(px(38.))
                        .line_height(relative(1.0))
                        .text_color(color)
                        .child(verdict.title),
                )
                .child(
                    div()
                        .text_size(px(13.))
                        .text_color(muted)
                        .line_clamp(2)
                        .child(verdict.hint.clone()),
                ),
        )
}

/// One row of the checklist: a state glyph, what is checked, and what is true right now.
fn check_row(check: &Check, p: Palette) -> Div {
    let color = state_color(check.state, col(p.muted));
    let icon = match check.state {
        CheckState::Ok => "icons/check.svg",
        CheckState::Wait => "icons/ellipsis.svg",
        CheckState::Bad => "icons/x.svg",
        CheckState::Off => "icons/minus.svg",
    };
    div()
        .flex()
        .items_center()
        .gap(px(12.))
        .px(px(14.))
        .min_h(px(34.))
        .py(px(3.))
        .child(
            div()
                .flex()
                .flex_none()
                .items_center()
                .justify_center()
                .size(px(20.))
                .rounded_full()
                .bg(color.opacity(0.18))
                .child(svg().path(icon).size(px(12.)).text_color(color)),
        )
        .child(
            div()
                .flex_none()
                .w(px(76.))
                .text_size(px(11.))
                .text_color(col(p.muted))
                .child(check.label.to_uppercase()),
        )
        .child(
            div()
                .flex_1()
                .min_w_0()
                .line_clamp(2)
                .text_size(px(13.))
                .text_color(if check.state == CheckState::Off {
                    col(p.muted)
                } else {
                    col(p.ink)
                })
                .child(check.detail.clone()),
        )
}

/// A thin rule between sections of the window.
fn separator(p: Palette) -> Div {
    div().h(px(1.)).flex_none().bg(col(p.muted).opacity(0.25))
}

/// The listening session as the server reports it: its own section between the signals and the
/// player, closed by separators. The state in its colour, then what it is about in full (it wraps
/// to two lines, nothing is cut to an ellipsis on a normal name). Fixed height, like the rest.
fn session_section(view: &SessionView, p: Palette) -> Div {
    let color = state_color(view.state, col(p.ink));
    div()
        .flex()
        .flex_col()
        .flex_none()
        .gap(px(4.))
        .h(px(84.))
        .child(
            div()
                .flex()
                .items_center()
                .justify_between()
                .text_size(px(11.))
                .text_color(col(p.muted))
                .child("LISTENING SESSION")
                .children(
                    view.position
                        .as_ref()
                        .map(|n| div().text_color(col(p.ink)).child(format!("TRACK {n}"))),
                ),
        )
        .child(
            div()
                .font_family(DISPLAY)
                .text_size(px(24.))
                .line_height(relative(1.0))
                .text_color(color)
                .child(view.headline),
        )
        .child(
            div()
                .line_clamp(2)
                .text_size(px(13.))
                .text_color(col(p.ink))
                .child(view.subtitle.clone()),
        )
}

/// What plays the music, as a menu that opens upwards from the footer: Spotify or Soloist.
fn player_menu(view: Entity<NowPlaying>, choice: Choice) -> impl IntoElement {
    Button::new("player-choice")
        .ghost()
        .compact()
        .label(choice.label())
        .dropdown_caret(true)
        .dropdown_menu_with_anchor(Anchor::BottomLeft, move |menu, _, _| {
            let pick = |choice: Choice| {
                let view = view.clone();
                move |_: &ClickEvent, _: &mut Window, cx: &mut App| {
                    view.update(cx, |this, cx| this.choose(choice, cx))
                }
            };
            menu.label("Music plays in")
                .item(
                    PopupMenuItem::new(Choice::SpotifyApp.label())
                        .checked(choice == Choice::SpotifyApp)
                        .on_click(pick(Choice::SpotifyApp)),
                )
                .item(
                    PopupMenuItem::new(Choice::Soloist.label())
                        .checked(choice == Choice::Soloist)
                        .on_click(pick(Choice::Soloist)),
                )
        })
}

/// A square icon button in the footer.
fn icon_button(id: &'static str, icon: &'static str, p: Palette) -> Stateful<Div> {
    div()
        .id(id)
        .flex()
        .flex_none()
        .items_center()
        .justify_center()
        .size(px(28.))
        .rounded(px(4.))
        .cursor_pointer()
        .hover(|s| s.bg(col(p.surface)))
        .child(svg().path(icon).size(px(14.)).text_color(col(p.muted)))
}

/// A plain text link in the footer.
fn link(id: &'static str, label: &'static str, p: Palette) -> Stateful<Div> {
    div()
        .id(id)
        .flex_none()
        .px(px(4.))
        .py(px(2.))
        .rounded(px(4.))
        .cursor_pointer()
        .hover(|s| s.text_color(col(p.ink)).bg(col(p.surface)))
        .child(label)
}

/// The filled button that confirms a footer field.
fn primary(id: &'static str, label: &'static str, p: Palette) -> Stateful<Div> {
    div()
        .id(id)
        .flex_none()
        .px(px(12.))
        .h(px(28.))
        .flex()
        .items_center()
        .rounded(px(4.))
        .bg(col(p.accent))
        .text_color(col(p.on_accent))
        .cursor_pointer()
        .hover(|s| s.opacity(0.85))
        .child(label)
}

/// The cross that closes a footer field.
fn close_button(id: &'static str, p: Palette) -> Stateful<Div> {
    div()
        .id(id)
        .flex()
        .flex_none()
        .items_center()
        .justify_center()
        .size(px(28.))
        .rounded(px(4.))
        .cursor_pointer()
        .hover(|s| s.bg(col(p.surface)))
        .child(
            svg()
                .path("icons/x.svg")
                .size(px(14.))
                .text_color(col(p.muted)),
        )
}

#[cfg(windows)]
fn saved_choice() -> Choice {
    crate::soloist::settings::effective(crate::soloist::settings::load_choice(), soloist_saved())
}

#[cfg(not(windows))]
fn saved_choice() -> Choice {
    Choice::SpotifyApp
}

fn save_choice(choice: Choice) -> Result<(), String> {
    crate::soloist::settings::save_choice(choice, crate::selector::changed())
}

#[cfg(windows)]
fn soloist_saved() -> bool {
    crate::soloist::settings::key(&crate::soloist::settings::store()).is_some()
}

#[cfg(not(windows))]
fn soloist_saved() -> bool {
    false
}

#[cfg(windows)]
fn save_soloist_key(input: &str) -> Result<(), String> {
    crate::soloist::settings::save_key(
        &crate::soloist::settings::store(),
        input,
        crate::selector::changed(),
    )
}

#[cfg(not(windows))]
fn save_soloist_key(_: &str) -> Result<(), String> {
    Err("Soloist needs Windows".into())
}

#[cfg(windows)]
fn forget_soloist_key() -> Result<(), String> {
    crate::soloist::settings::forget_key(
        &crate::soloist::settings::store(),
        crate::selector::changed(),
    )
}

#[cfg(not(windows))]
fn forget_soloist_key() -> Result<(), String> {
    Ok(())
}

/// Opens the folder `soloist.exe` goes in, creating it first.
#[cfg(windows)]
fn open_soloist_folder() -> Result<(), String> {
    let home = crate::soloist::process::home().ok_or("No local app data folder")?;
    std::fs::create_dir_all(&home).map_err(|e| e.to_string())?;
    std::process::Command::new("explorer")
        .arg(&home)
        .spawn()
        .map(drop)
        .map_err(|e| e.to_string())
}

/// Opens a web page in the default browser.
#[cfg(windows)]
fn open_web_page(url: &str) -> Result<(), String> {
    use crate::remote::auth::Browser;
    crate::remote::WindowsBrowser.open(url)
}

#[cfg(not(windows))]
fn open_web_page(_: &str) -> Result<(), String> {
    Err("needs Windows".into())
}

#[cfg(not(windows))]
fn open_soloist_folder() -> Result<(), String> {
    Err("Soloist needs Windows".into())
}

/// A small outlined action in the footer.
fn action(id: &'static str, label: &'static str, p: Palette) -> Stateful<Div> {
    div()
        .id(id)
        .flex()
        .flex_none()
        .items_center()
        .px(px(12.))
        .h(px(28.))
        .rounded(px(4.))
        .border_1()
        .border_color(col(p.accent))
        .text_color(col(p.accent))
        .cursor_pointer()
        .hover(|s| s.bg(col(p.surface)))
        .child(label)
}

impl Render for NowPlaying {
    fn render(&mut self, window: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let snap = lock(&self.shared).clone();
        let remote = lock(&self.remote).clone();
        let now = Instant::now();
        let p = Palette::from_tint(snap.artwork.as_ref().map(|a| a.tint));
        self.apply_theme(p, cx);
        self.follow_volume(&snap, window, cx);
        let cover = self.cover_image(snap.artwork.as_ref());

        let enabled = snap.can_control();
        let playing = snap.playback == player::Playback::Playing;

        let send = |command: fn() -> Command| {
            let commands = self.commands.clone();
            cx.listener(move |_, _, _, _| {
                let _ = commands.send(Request::local(command()));
            })
        };

        // The point of the window: is the link good, and if not, what to fix.
        let mut verdict = status::verdict(&snap, &remote, now);
        let checklist = div()
            .flex()
            .flex_col()
            .flex_none()
            .py(px(4.))
            .rounded(px(6.))
            .bg(col(p.surface))
            .children(
                status::checks(&snap, &remote, now)
                    .iter()
                    .map(|c| check_row(c, p)),
            );

        // What plays: the cover, the track, the artist, and the album in full (up to two lines).
        let thumb = div()
            .flex_none()
            .size(px(88.))
            .rounded(px(4.))
            .overflow_hidden()
            .bg(col(p.surface))
            .children(cover.map(|image| img(image).size_full().object_fit(ObjectFit::Cover)));
        let (title, artist, album) = if enabled {
            (
                snap.title.to_uppercase(),
                Some(snap.artist.clone()),
                snap.album_line().map(str::to_string),
            )
        } else {
            ("Nothing playing".to_uppercase(), None, None)
        };
        let track = div()
            .flex()
            .flex_col()
            .flex_1()
            .min_w_0()
            .gap(px(4.))
            .child(
                div()
                    .font_family(DISPLAY)
                    .text_size(px(20.))
                    .line_height(relative(1.05))
                    .line_clamp(2)
                    .child(title),
            )
            .children(artist.map(|a| div().truncate().text_size(px(13.)).child(a)))
            .children(album.map(|a| {
                div()
                    .line_clamp(2)
                    .text_size(px(12.))
                    .text_color(col(p.muted))
                    .child(a)
            }));
        let now_playing = div()
            .flex()
            .flex_none()
            .items_center()
            .gap(px(14.))
            .h(px(92.))
            .child(thumb)
            .child(track);

        // The ruler.
        let progress = snap.progress();
        let mut ruler = div().relative().w_full().h(px(40.)).mt(px(10.));
        for t in ticks(snap.length) {
            let lit = t.fraction <= progress;
            let (top, height) = match t.kind {
                TickKind::Major => (0., 22.),
                TickKind::Minor => (8., 14.),
            };
            ruler = ruler.child(
                div()
                    .absolute()
                    .left(relative(t.fraction))
                    .top(px(top))
                    .w(px(1.5))
                    .h(px(height))
                    .bg(if lit {
                        col(p.accent)
                    } else {
                        col(p.muted).opacity(0.4)
                    }),
            );
            if let Some(minute) = t.label {
                ruler = ruler.child(
                    div()
                        .absolute()
                        .left(relative(t.fraction))
                        .top(px(26.))
                        .ml(px(-3.))
                        .text_size(px(10.))
                        .text_color(col(p.muted))
                        .child(minute.to_string()),
                );
            }
        }
        if !snap.length.is_zero() {
            ruler = ruler
                .child(
                    div()
                        .absolute()
                        .left(relative(progress))
                        .top(px(-2.))
                        .ml(px(-1.))
                        .w(px(2.))
                        .h(px(26.))
                        .bg(col(p.ink)),
                )
                .child(
                    div()
                        .absolute()
                        .left(relative(progress))
                        .top(px(-8.))
                        .ml(px(-4.))
                        .size(px(8.))
                        .rounded_full()
                        .bg(col(p.ink)),
                );
        }
        let timeline =
            div()
                .flex()
                .flex_col()
                .h(px(62.))
                .flex_none()
                .when(!snap.length.is_zero(), |d| {
                    d.child(
                        div()
                            .flex()
                            .justify_between()
                            .text_size(px(12.))
                            .child(div().child(format_time(snap.position)))
                            .child(
                                div()
                                    .text_color(col(p.muted))
                                    .child(format_time(snap.length)),
                            ),
                    )
                    .child(ruler)
                });

        // Spotify's sound right now: a line that stays put and moves with it, in a small box of its own.
        let trace = lock(&self.scope).trace(TRACE_POINTS, now);
        let (line, baseline) = (col(p.accent), col(p.muted).opacity(0.3));
        let wave = div()
            .flex_none()
            .h(px(36.))
            .px(px(8.))
            .rounded(px(4.))
            .bg(col(p.surface))
            .child(
                canvas(
                    |bounds, _, _| bounds,
                    move |_, bounds, window, _| {
                        let middle = bounds.center().y;
                        let reach = bounds.size.height * 0.42;
                        let across = |i: usize, y| {
                            point(
                                bounds.left()
                                    + bounds.size.width * (i as f32 / (TRACE_POINTS - 1) as f32),
                                y,
                            )
                        };

                        let mut rule = PathBuilder::stroke(px(1.));
                        rule.move_to(across(0, middle));
                        rule.line_to(across(TRACE_POINTS - 1, middle));
                        if let Ok(path) = rule.build() {
                            window.paint_path(path, baseline);
                        }

                        let mut wave = PathBuilder::stroke(px(1.5));
                        for (i, level) in trace.iter().enumerate() {
                            let at = across(i, middle - reach * *level);
                            if i == 0 {
                                wave.move_to(at);
                            } else {
                                wave.line_to(at);
                            }
                        }
                        if let Ok(path) = wave.build() {
                            window.paint_path(path, line);
                        }
                    },
                )
                .size_full(),
            );

        // Transport and volume on one row.
        let hover = col(p.surface);
        let button = |id, icon, size, glyph, fg, fill, hover, nudge| {
            control(
                Control {
                    id,
                    icon,
                    size,
                    glyph,
                    fg,
                    fill,
                    hover,
                    nudge,
                },
                enabled,
            )
        };
        let controls = div()
            .flex()
            .flex_none()
            .items_center()
            .gap(px(10.))
            .child(
                button(
                    "previous",
                    "icons/skip-back.svg",
                    32.,
                    16.,
                    col(p.ink),
                    None,
                    hover,
                    0.,
                )
                .on_click(send(|| Command::Previous)),
            )
            .child(
                button(
                    "toggle",
                    if playing {
                        "icons/pause.svg"
                    } else {
                        "icons/play.svg"
                    },
                    38.,
                    16.,
                    col(p.on_accent),
                    Some(col(p.accent)),
                    col(p.accent).opacity(0.85),
                    // A play triangle's weight sits left of its box; shift it right to look centred.
                    if playing { 0. } else { 2. },
                )
                .on_click(send(|| Command::TogglePlayPause)),
            )
            .child(
                button(
                    "next",
                    "icons/skip-forward.svg",
                    32.,
                    16.,
                    col(p.ink),
                    None,
                    hover,
                    0.,
                )
                .on_click(send(|| Command::Next)),
            );
        let volume = div()
            .flex()
            .flex_1()
            .min_w_0()
            .items_center()
            .gap(px(8.))
            .child(
                svg()
                    .path("icons/volume-2.svg")
                    .size(px(16.))
                    .text_color(col(p.muted)),
            )
            .child(
                div().flex_1().child(
                    Slider::new(&self.volume)
                        .bg(col(p.accent))
                        .text_color(col(p.ink))
                        .disabled(!enabled || snap.volume.is_none()),
                ),
            );
        let transport = div()
            .flex()
            .flex_none()
            .items_center()
            .gap(px(16.))
            .child(controls)
            .child(volume);

        // What went wrong with the last local command, if anything.
        let problem = snap
            .notice
            .clone()
            .map(|n| format!("Last action failed: {n}"));
        let notice = div()
            .h(px(16.))
            .flex_none()
            .text_size(px(12.))
            .text_color(col(p.warn))
            .children(problem);

        // Footer: what plays the music on the left, the server on the right; each opens its window.
        let player_menu = player_menu(cx.entity(), self.choice);
        let soloist_settings = cx.listener(|this, _, _, cx| this.open_soloist_window(cx));
        let server_settings = cx.listener(|this, _, _, cx| this.open_server_window(cx));
        let link_status = server::model(&remote.link, self.server.as_deref()).status.0;
        let hint_color = match &self.soloist_error {
            Some(error) => {
                verdict.hint = error.clone();
                col(p.warn)
            }
            None => col(p.muted),
        };
        let footer = div()
            .flex()
            .flex_none()
            .items_center()
            .gap(px(8.))
            .h(px(52.))
            .px(px(24.))
            .border_t_1()
            .border_color(col(p.muted).opacity(0.25))
            .text_size(px(12.))
            .text_color(col(p.muted))
            .child(player_menu)
            .when(self.choice == Choice::Soloist, |d| {
                d.child(
                    icon_button("soloist-settings", "icons/settings.svg", p)
                        .on_click(soloist_settings),
                )
            })
            .child(div().flex_1())
            .child(
                div()
                    .id("server-settings")
                    .flex()
                    .flex_none()
                    .items_center()
                    .gap(px(8.))
                    .px(px(8.))
                    .h(px(28.))
                    .rounded(px(4.))
                    .cursor_pointer()
                    .hover(|s| s.text_color(col(p.ink)).bg(col(p.surface)))
                    .on_click(server_settings)
                    .child(
                        div()
                            .size(px(8.))
                            .rounded_full()
                            .bg(status_color(link_status)),
                    )
                    .child(server::host(self.server.as_deref())),
            );

        div()
            .size_full()
            .flex()
            .flex_col()
            .bg(linear_gradient(
                180.,
                linear_color_stop(col(p.bg), 0.),
                linear_color_stop(col(p.bg_end), 1.),
            ))
            .text_color(col(p.ink))
            .font_family(MONO)
            .child(
                // Nothing clickable in here: Windows treats the whole bar as the window caption.
                TitleBar::new().child(
                    div()
                        .text_size(px(11.))
                        .text_color(col(p.muted))
                        .child("PREMIÈRE ÉCOUTE"),
                ),
            )
            .child(
                div()
                    .flex()
                    .flex_col()
                    .flex_1()
                    .min_h_0()
                    .gap(px(14.))
                    .px(px(24.))
                    .pt(px(8.))
                    .pb(px(14.))
                    .child(verdict_view(&verdict, hint_color))
                    .child(checklist)
                    .child(separator(p))
                    .child(session_section(&status::session_view(&remote), p))
                    .child(separator(p))
                    .child(now_playing)
                    .child(timeline)
                    .child(wave)
                    .child(transport)
                    .child(notice),
            )
            .child(footer)
    }
}

/// Holds the dev-only preview switches read from `PLAYER_UI_PREVIEW` (comma separated):
/// a remote state (`connected`, `connecting`, `offline`, `unauthorized`, `failed`), `idle`
/// (nothing playing), `sample` (a fixed playing track with long names), `no-session` and `preparing`
/// (with `connected`: what the server says about the session), `connect` (the Server window open) and
/// `soloist` (the Soloist window open).
pub struct Preview {
    pub remote: Option<RemoteStatus>,
    pub snapshot: Option<Snapshot>,
    /// Open the Server window at start (`connect`).
    pub server_open: bool,
    /// Open the Soloist window at start (`soloist`).
    pub soloist_open: bool,
}

pub fn preview() -> Preview {
    let raw = std::env::var("PLAYER_UI_PREVIEW").unwrap_or_default();
    let now = Instant::now();
    let has = |name: &str| raw.split(',').any(|k| k.trim() == name);
    let snapshot = if has("sample") {
        Some(Snapshot {
            running: true,
            playback: player::Playback::Playing,
            title: "Everything Is Recorded By Night".into(),
            artist: "Sampha and The Avalanches".into(),
            album: "A Long Album Title (Deluxe Edition)".into(),
            position: Duration::from_secs(95),
            length: Duration::from_secs(262),
            volume: Some(0.6),
            ..Snapshot::default()
        })
    } else if has("idle") {
        Some(Snapshot::not_running())
    } else {
        None
    };
    let mut remote = raw
        .split(',')
        .find_map(|k| RemoteStatus::preview(k.trim(), now));
    // `no-session` and `preparing` change what a previewed live link says about the session.
    if let Some(info) = remote.as_mut().and_then(|r| r.session.as_mut()) {
        if has("no-session") {
            *info = SessionInfo {
                state: SessionState::None,
                source: None,
                name: None,
                track_number: None,
                track_count: None,
            };
        } else if has("preparing") {
            info.state = SessionState::Preparing;
            info.track_number = None;
        }
    }
    Preview {
        remote,
        snapshot,
        server_open: has("connect"),
        soloist_open: has("soloist"),
    }
}

/// Keeps a previewed live link sending, so the window does not report it as stale after 5 s.
pub fn keep_link_fresh(remote: Arc<Mutex<RemoteStatus>>) {
    std::thread::spawn(move || {
        loop {
            {
                let mut status = lock(&remote);
                if matches!(status.link, Link::Connected) {
                    status.exchange.last_snapshot_at = Some(Instant::now());
                    status.heard_at = Some(Instant::now());
                }
            }
            std::thread::sleep(Duration::from_secs(1));
        }
    });
}

/// Feeds the scope with a believable pulse, for previews without Spotify.
pub fn fake_sound(scope: Arc<Mutex<Scope>>) {
    std::thread::spawn(move || {
        let start = Instant::now();
        let mut sample = 0u64;
        loop {
            let t = start.elapsed().as_secs_f32();
            let beat = (t * 2.2 * std::f32::consts::TAU).sin().abs().powf(3.0);
            let level = 0.12 + 0.6 * beat * (0.55 + 0.35 * (t * 0.7).sin());
            let samples: Vec<f32> = (0..1_200)
                .map(|_| {
                    let x = sample as f32 / 48_000.0 * std::f32::consts::TAU;
                    sample += 1;
                    level
                        * (0.6 * (x * 140.0).sin()
                            + 0.3 * (x * 420.0).sin()
                            + 0.1 * (x * 1300.0).sin())
                })
                .collect();
            lock(&scope).push(&samples, Instant::now());
            std::thread::sleep(Duration::from_millis(25));
        }
    });
}
