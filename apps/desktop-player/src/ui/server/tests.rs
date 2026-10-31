// Not `use super::*`: the parent imports `gpui_kit::*`, whose `test` attribute would replace `#[test]`.
use super::{Account, host, model};
use crate::light::Light;
use crate::remote_status::Link;
use crate::status::CheckState;
use std::time::Duration;

const URL: Option<&str> = Some("http://localhost:4000");

#[test]
fn linked_is_green_and_signed_in() {
    let m = model(&Link::Connected, URL);
    assert_eq!(m.status, (Light::Green, "Linked"));
    assert_eq!(m.address.value, "localhost:4000");
    assert_eq!(m.address.state, CheckState::Ok);
    assert_eq!(
        (m.account.state, m.account.value.as_str(), m.action),
        (CheckState::Ok, "Signed in", Account::SignOut)
    );
}

#[test]
fn without_a_server_it_is_local_only() {
    let m = model(&Link::Disabled, None);
    assert_eq!(m.status, (Light::Grey, "Local only"));
    assert_eq!(m.address.state, CheckState::Off);
    assert_eq!(m.action, Account::Nothing);
}

#[test]
fn signed_out_offers_to_sign_in() {
    let m = model(&Link::Unauthorized, URL);
    assert_eq!(m.status, (Light::Red, "Signed out"));
    assert_eq!(m.address.state, CheckState::Ok);
    assert_eq!(
        (m.account.state, m.action),
        (CheckState::Bad, Account::SignIn)
    );
}

#[test]
fn waiting_for_the_browser_can_be_cancelled() {
    let m = model(&Link::SigningIn, URL);
    assert_eq!(m.status, (Light::Amber, "Signing in"));
    assert_eq!(
        (m.account.state, m.action),
        (CheckState::Wait, Account::Cancel)
    );
}

#[test]
fn connection_trouble_shows_under_the_address() {
    let m = model(
        &Link::Offline {
            retry_in: Duration::from_secs(12),
        },
        URL,
    );
    assert_eq!(m.status, (Light::Amber, "Offline"));
    assert_eq!(m.address.state, CheckState::Wait);
    assert_eq!(m.address.note.as_deref(), Some("Offline, retry in 12 s"));
    assert_eq!(m.action, Account::SignOut);

    let m = model(&Link::Failed("bad address".into()), URL);
    assert_eq!(m.status, (Light::Red, "Error"));
    assert_eq!(m.address.state, CheckState::Bad);
    assert_eq!(m.address.note.as_deref(), Some("bad address"));
}

#[test]
fn the_footer_shows_the_host_alone() {
    assert_eq!(
        host(Some("https://premiere-ecoute.fr")),
        "premiere-ecoute.fr"
    );
    assert_eq!(host(Some("http://localhost:4000/")), "localhost:4000");
    assert_eq!(host(None), "Local only");
}
