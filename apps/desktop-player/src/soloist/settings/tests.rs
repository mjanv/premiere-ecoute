use super::*;
use crate::remote::credentials::MemoryStore;

#[test]
fn a_key_is_trimmed_and_must_look_like_one() {
    assert_eq!(parse_key("  abcDEF123-_.  "), Ok("abcDEF123-_.".into()));
    assert!(parse_key("").is_err());
    assert!(parse_key("   ").is_err());
    assert!(parse_key("two words").is_err());
    assert!(parse_key("--pair").is_err());
    assert!(parse_key("clé").is_err());
    assert!(parse_key(&"a".repeat(513)).is_err());
}

#[test]
fn saving_and_forgetting_the_key_changes_the_choice() {
    static CHANGED: AtomicU64 = AtomicU64::new(0);
    let store = MemoryStore::default();
    assert_eq!(key(&store), None);
    save_key(&store, " k3y ", &CHANGED).unwrap();
    assert_eq!(key(&store), Some("k3y".into()));
    assert_eq!(CHANGED.load(Ordering::Relaxed), 1);
    assert!(save_key(&store, "bad key", &CHANGED).is_err());
    assert_eq!(CHANGED.load(Ordering::Relaxed), 1);
    forget_key(&store, &CHANGED).unwrap();
    assert_eq!(key(&store), None);
    assert_eq!(CHANGED.load(Ordering::Relaxed), 2);
}

#[test]
fn soloist_plays_only_when_chosen_and_a_key_is_saved() {
    assert_eq!(effective(Some(Choice::Soloist), true), Choice::Soloist);
    assert_eq!(effective(Some(Choice::Soloist), false), Choice::SpotifyApp);
    assert_eq!(
        effective(Some(Choice::SpotifyApp), true),
        Choice::SpotifyApp
    );
    assert_eq!(effective(None, false), Choice::SpotifyApp);
}

#[test]
fn a_key_saved_before_there_was_a_choice_keeps_soloist_on() {
    assert_eq!(effective(None, true), Choice::Soloist);
}

fn temp(name: &str) -> std::path::PathBuf {
    let dir = std::env::temp_dir().join(format!("pep-choice-{name}-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    dir
}

#[test]
fn the_choice_is_kept_between_runs() {
    let dir = temp("kept");
    assert_eq!(load_choice_from(&dir), None);
    save_choice_to(&dir, Choice::Soloist).unwrap();
    assert_eq!(load_choice_from(&dir), Some(Choice::Soloist));
    save_choice_to(&dir, Choice::SpotifyApp).unwrap();
    assert_eq!(load_choice_from(&dir), Some(Choice::SpotifyApp));
    let _ = std::fs::remove_dir_all(&dir);
}

#[test]
fn an_unknown_saved_choice_is_no_choice() {
    let dir = temp("unknown");
    std::fs::create_dir_all(&dir).unwrap();
    std::fs::write(dir.join(CHOICE_FILE), "vinyl").unwrap();
    assert_eq!(load_choice_from(&dir), None);
    let _ = std::fs::remove_dir_all(&dir);
}
