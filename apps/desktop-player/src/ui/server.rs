//! The Server window: where the player sends its data, and the account it signed in with. Opened
//! from the server entry on the right of the footer. `model` decides what it says (pure, tested);
//! `render` only draws it.

use super::settings::{Line, frame, line, row, value};
use super::{NowPlaying, Palette, action, close_button, col, link, lock, primary};
use crate::light::Light;
use crate::remote_status::Link;
use crate::status::CheckState;
use gpui_kit::component::input::{Input, InputEvent, InputState};
use gpui_kit::prelude::FluentBuilder as _;
use gpui_kit::*;
use std::time::Duration;

const REPAINT: Duration = Duration::from_millis(500);

/// What the account row offers.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Account {
    SignIn,
    SignOut,
    /// Stop waiting for the browser.
    Cancel,
    Nothing,
}

pub struct Model {
    /// The pill at the top, and the dot in the footer: its colour and its word.
    pub status: (Light, &'static str),
    pub address: Line,
    pub account: Line,
    pub action: Account,
}

/// `server` is the address the link talks to; `None` when the player runs on its own.
pub fn model(link: &Link, server: Option<&str>) -> Model {
    let Some(server) = server else {
        return Model {
            status: (Light::Grey, "Local only"),
            address: line(
                CheckState::Off,
                "Not linked",
                Some("The player works on its own"),
            ),
            account: line(CheckState::Off, "Not linked", None),
            action: Account::Nothing,
        };
    };
    let retry;
    let (status, address, note) = match link {
        Link::Connected => ((Light::Green, "Linked"), CheckState::Ok, None),
        Link::Connecting => (
            (Light::Amber, "Connecting"),
            CheckState::Wait,
            Some("Connecting"),
        ),
        Link::SigningIn => ((Light::Amber, "Signing in"), CheckState::Ok, None),
        Link::Offline { retry_in } => {
            retry = format!("Offline, retry in {} s", retry_in.as_secs().max(1));
            (
                (Light::Amber, "Offline"),
                CheckState::Wait,
                Some(retry.as_str()),
            )
        }
        Link::Unauthorized => ((Light::Red, "Signed out"), CheckState::Ok, None),
        Link::Failed(reason) => (
            (Light::Red, "Error"),
            CheckState::Bad,
            Some(reason.as_str()),
        ),
        Link::Disabled => ((Light::Amber, "Starting"), CheckState::Wait, None),
    };
    let (account, action) = match link {
        Link::Connected | Link::Connecting | Link::Offline { .. } => {
            (line(CheckState::Ok, "Signed in", None), Account::SignOut)
        }
        Link::Unauthorized => (
            line(
                CheckState::Bad,
                "Signed out",
                Some("Sign in with your Twitch account"),
            ),
            Account::SignIn,
        ),
        Link::SigningIn => (
            line(
                CheckState::Wait,
                "Waiting for the browser",
                Some("Approve the player in the page that opened"),
            ),
            Account::Cancel,
        ),
        Link::Failed(_) | Link::Disabled => {
            (line(CheckState::Off, "Unknown", None), Account::Nothing)
        }
    };
    Model {
        status,
        address: line(address, &host(Some(server)), note),
        account,
        action,
    }
}

/// The server as the footer shows it: the host alone.
pub fn host(server: Option<&str>) -> String {
    match server {
        Some(url) => {
            let rest = url.split_once("://").map_or(url, |(_, rest)| rest);
            rest.trim_end_matches('/').to_string()
        }
        None => "Local only".into(),
    }
}

pub struct ServerPanel {
    main: WeakEntity<NowPlaying>,
    address_input: Entity<InputState>,
    /// The address row shows the field instead of the address.
    changing: bool,
    /// The last action's error.
    error: Option<String>,
}

impl ServerPanel {
    pub fn new(window: &mut Window, cx: &mut Context<Self>, main: WeakEntity<NowPlaying>) -> Self {
        let address_input = cx.new(|cx| {
            InputState::new(window, cx)
                .placeholder("https://…")
                .default_value(
                    crate::remote::config::load()
                        .unwrap_or_else(|| crate::remote::config::DEFAULT_SERVER.to_string()),
                )
        });
        cx.subscribe_in(
            &address_input,
            window,
            |this, _, event: &InputEvent, _, cx| {
                if matches!(event, InputEvent::PressEnter { .. }) {
                    this.connect(cx);
                }
            },
        )
        .detach();
        // The link changes on its own: repaint while the window is open.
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
            address_input,
            changing: false,
            error: None,
        }
    }

    fn connect(&mut self, cx: &mut Context<Self>) {
        let text = self.address_input.read(cx).value();
        let connected = self
            .main
            .update(cx, |main, cx| main.connect_to(&text, cx))
            .unwrap_or_else(|_| Err("The player window is closed".into()));
        match connected {
            Ok(()) => {
                self.changing = false;
                self.error = None;
            }
            Err(message) => self.error = Some(message),
        }
        cx.notify();
    }

    fn with_main(
        &mut self,
        cx: &mut Context<Self>,
        f: impl FnOnce(&mut NowPlaying, &mut Context<NowPlaying>),
    ) {
        self.error = None;
        let _ = self.main.update(cx, f);
        cx.notify();
    }
}

impl Render for ServerPanel {
    fn render(&mut self, _: &mut Window, cx: &mut Context<Self>) -> impl IntoElement {
        let (state, server) = self
            .main
            .read_with(cx, |main, _| {
                (lock(&main.remote).link.clone(), main.server.clone())
            })
            .unwrap_or((Link::Disabled, None));
        // Neutral: the same slate whatever the cover.
        let p = Palette::from_tint(None);
        let m = model(&state, server.as_deref());
        let editing = server.is_none() || self.changing;

        let connect = cx.listener(|this, _, _, cx| this.connect(cx));
        let change = cx.listener(|this, _, _, cx| {
            this.changing = true;
            this.error = None;
            cx.notify();
        });
        let cancel = cx.listener(|this, _, _, cx| {
            this.changing = false;
            this.error = None;
            cx.notify();
        });
        let disconnect = cx.listener(|this, _, _, cx| this.with_main(cx, NowPlaying::disconnect));
        let sign_in = cx.listener(|this, _, _, cx| this.with_main(cx, NowPlaying::sign_in));
        let sign_out = cx.listener(|this, _, _, cx| this.with_main(cx, NowPlaying::sign_out));
        let cancel_sign_in =
            cx.listener(|this, _, _, cx| this.with_main(cx, NowPlaying::cancel_sign_in));

        let address_value = if editing {
            div()
                .text_size(px(12.))
                .child(Input::new(&self.address_input))
                .into_any_element()
        } else {
            value(&m.address, p)
        };
        let address_action = if editing {
            div()
                .flex()
                .items_center()
                .gap(px(4.))
                .text_size(px(12.))
                .child(primary("connect", "Connect", p).on_click(connect))
                .when(server.is_some(), |d| {
                    d.child(close_button("cancel-address", p).on_click(cancel))
                })
                .into_any_element()
        } else {
            div()
                .flex()
                .items_center()
                .gap(px(4.))
                .text_size(px(12.))
                .text_color(col(p.muted))
                .child(link("change-server", "Change", p).on_click(change))
                .child(
                    link("disconnect", "Disconnect", p)
                        .text_color(col(p.warn))
                        .on_click(disconnect),
                )
                .into_any_element()
        };
        let account_action = match m.action {
            Account::SignIn => Some(
                div()
                    .text_size(px(12.))
                    .child(action("sign-in", "Sign in", p).on_click(sign_in))
                    .into_any_element(),
            ),
            Account::SignOut => Some(
                div()
                    .text_size(px(12.))
                    .text_color(col(p.muted))
                    .child(link("sign-out", "Sign out", p).on_click(sign_out))
                    .into_any_element(),
            ),
            Account::Cancel => Some(
                div()
                    .text_size(px(12.))
                    .text_color(col(p.muted))
                    .child(link("cancel-sign-in", "Cancel", p).on_click(cancel_sign_in))
                    .into_any_element(),
            ),
            Account::Nothing => None,
        };

        frame(
            "Server",
            m.status,
            p,
            div()
                .flex()
                .flex_col()
                .child(row("Address", address_value, Some(address_action), p))
                .child(row("Account", value(&m.account, p), account_action, p))
                .child(
                    div()
                        .pt(px(10.))
                        .text_size(px(12.))
                        .text_color(col(p.warn))
                        .line_clamp(2)
                        .children(self.error.clone()),
                ),
        )
    }
}

#[cfg(test)]
mod tests;
