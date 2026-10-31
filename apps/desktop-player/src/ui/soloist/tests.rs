// Not `use super::*`: the parent imports `gpui_kit::*`, whose `test` attribute would replace `#[test]`.
use super::{Choice, Health, Setup, model};
use crate::light::Light;
use crate::status::CheckState;

fn setup(choice: Choice, has_key: bool, exe: bool, health: Health) -> Setup {
    Setup {
        choice,
        has_key,
        exe,
        health,
        days_left: Some(88),
    }
}

#[test]
fn ready_says_so_on_every_row() {
    let m = model(&setup(Choice::Soloist, true, true, Health::Ready));
    assert_eq!(m.status, (Light::Green, "Ready"));
    assert_eq!(
        (m.key.state, m.key.value.as_str()),
        (CheckState::Ok, "Saved")
    );
    assert_eq!(m.program.state, CheckState::Ok);
    assert_eq!(m.program.note.as_deref(), Some("Build expires in 88 days"));
    assert_eq!(m.pairing.state, CheckState::Ok);
}

#[test]
fn a_build_close_to_its_end_is_a_warning() {
    let mut s = setup(Choice::Soloist, true, true, Health::Ready);
    s.days_left = Some(5);
    assert_eq!(model(&s).program.state, CheckState::Wait);
    s.days_left = Some(1);
    assert_eq!(
        model(&s).program.note.as_deref(),
        Some("Build expires in 1 day")
    );
    s.days_left = None;
    let m = model(&s);
    assert_eq!((m.program.state, m.program.note), (CheckState::Ok, None));
}

#[test]
fn spotify_chosen_is_not_in_use() {
    let m = model(&setup(Choice::SpotifyApp, true, true, Health::Ready));
    assert_eq!(m.status, (Light::Grey, "Not in use"));
    assert_eq!(m.pairing.state, CheckState::Off);
}

#[test]
fn what_is_missing_is_set_up() {
    let m = model(&setup(Choice::SpotifyApp, false, false, Health::Starting));
    assert_eq!(m.status, (Light::Amber, "Set up"));
    assert_eq!(m.key.state, CheckState::Bad);
    assert_eq!(m.program.state, CheckState::Bad);
    let m = model(&setup(Choice::Soloist, true, false, Health::Stopped));
    assert_eq!(m.status, (Light::Amber, "Set up"));
    assert_eq!(m.program.value, "Not found");
}

#[test]
fn each_health_has_its_status_and_pairing_line() {
    let m = |h| model(&setup(Choice::Soloist, true, true, h));
    assert_eq!(m(Health::NotPaired).status, (Light::Amber, "Not paired"));
    assert_eq!(m(Health::NotPaired).pairing.state, CheckState::Wait);
    assert!(
        m(Health::NotPaired)
            .pairing
            .note
            .unwrap()
            .contains("Premiere Ecoute")
    );
    assert_eq!(m(Health::Starting).status, (Light::Amber, "Starting"));
    assert_eq!(m(Health::Stopped).status, (Light::Red, "Stopped"));
    assert_eq!(m(Health::Expired).status, (Light::Red, "Expired"));
    assert_eq!(m(Health::Expired).program.value, "Expired");
    assert_eq!(m(Health::Expired).program.state, CheckState::Bad);
}
