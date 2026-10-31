//! What the settings windows (Soloist, Server) share: a fixed neutral frame with a title and a
//! status pill, then rows with a label, a value with a note under it, and an action.

use super::{MONO, Palette, col, status_color};
use crate::light::Light;
use crate::status::CheckState;
use gpui_kit::component::TitleBar;
use gpui_kit::*;

/// One settings row: its value, an optional line under it, and how it is going.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Line {
    pub value: String,
    pub note: Option<String>,
    pub state: CheckState,
}

pub fn line(state: CheckState, value: &str, note: Option<&str>) -> Line {
    Line {
        value: value.into(),
        note: note.map(str::to_string),
        state,
    }
}

/// The colour of a row's value.
fn value_color(state: CheckState, p: Palette) -> Hsla {
    match state {
        CheckState::Ok => col(p.ink),
        CheckState::Off => col(p.muted),
        CheckState::Wait | CheckState::Bad => col(p.warn),
    }
}

/// A settings row: the label, the value with its note, and an action on the right.
pub fn row(label: &'static str, value: AnyElement, action: Option<AnyElement>, p: Palette) -> Div {
    div()
        .flex()
        .items_center()
        .gap(px(12.))
        .min_h(px(56.))
        .py(px(10.))
        .border_b_1()
        .border_color(col(p.muted).opacity(0.2))
        .child(
            div()
                .flex_none()
                .w(px(76.))
                .text_size(px(12.))
                .text_color(col(p.muted))
                .child(label),
        )
        .child(div().flex_1().min_w_0().child(value))
        .children(action)
}

pub fn value(l: &Line, p: Palette) -> AnyElement {
    div()
        .flex()
        .flex_col()
        .gap(px(2.))
        .child(
            div()
                .text_size(px(13.))
                .text_color(value_color(l.state, p))
                // One line: a value too long ends with an ellipsis, never breaks mid-word.
                .truncate()
                .child(l.value.clone()),
        )
        .children(l.note.clone().map(|note| {
            div()
                .text_size(px(11.))
                .text_color(col(p.muted))
                .line_clamp(2)
                .child(note)
        }))
        .into_any_element()
}

/// The small rounded status at the top right.
fn pill(light: Light, word: &'static str, p: Palette) -> Div {
    let color = status_color(light);
    div()
        .flex()
        .flex_none()
        .items_center()
        .gap(px(6.))
        .px(px(10.))
        .h(px(24.))
        .rounded_full()
        .bg(color.opacity(0.15))
        .text_size(px(12.))
        .text_color(col(p.ink))
        .child(div().size(px(8.)).rounded_full().bg(color))
        .child(word)
}

/// A settings window: the title bar in the window's colour, the title and its status pill, then
/// `body`.
pub fn frame(
    title: &'static str,
    status: (Light, &'static str),
    p: Palette,
    body: impl IntoElement,
) -> Div {
    div()
        .size_full()
        .flex()
        .flex_col()
        .bg(col(p.bg))
        .text_color(col(p.ink))
        .font_family(MONO)
        // The title bar takes the window's colour, not the cover's.
        .child(TitleBar::new().bg(col(p.bg)).border_color(col(p.bg)))
        .child(
            div()
                .flex()
                .flex_col()
                .flex_1()
                .min_h_0()
                .px(px(24.))
                .pb(px(16.))
                .child(
                    div()
                        .flex()
                        .items_center()
                        .pb(px(12.))
                        .border_b_1()
                        .border_color(col(p.muted).opacity(0.2))
                        .child(div().flex_1().text_size(px(16.)).child(title))
                        .child(pill(status.0, status.1, p)),
                )
                .child(body),
        )
}

/// The options of a settings window: fixed size, centred, titled (the title also lets
/// `tools/shot.sh` find it).
pub fn window_options(title: &'static str, width: f32, height: f32, cx: &App) -> WindowOptions {
    WindowOptions {
        window_bounds: Some(WindowBounds::Windowed(Bounds::centered(
            None,
            size(px(width), px(height)),
            cx,
        ))),
        is_resizable: false,
        titlebar: Some(TitlebarOptions {
            title: Some(title.into()),
            ..TitleBar::title_bar_options()
        }),
        ..TitleBar::window_options()
    }
}
