use super::*;
use std::cell::RefCell;

const ABC_SHA: &str = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad";

fn v(text: &str) -> Version {
    Version::parse(text).unwrap()
}

fn url(version: &str) -> String {
    format!("{URL_PREFIX}v{version}/premiere-ecoute-player-{version}-setup.exe")
}

fn manifest_json(version: &str, sha: &str, min: Option<&str>) -> String {
    let min = min.map_or("null".to_string(), |m| format!("\"{m}\""));
    format!(
        r#"{{"version":"{version}","url":"{}","sha256":"{sha}","min_version":{min}}}"#,
        url(version)
    )
}

fn temp_dir(name: &str) -> PathBuf {
    let dir = std::env::temp_dir().join(format!("pe-update-{name}-{}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    dir
}

/// Serves a manifest and an installer body, and counts what was asked.
struct FakeNet {
    manifest: Result<String, String>,
    body: &'static [u8],
    downloads: RefCell<u32>,
}

impl FakeNet {
    fn new(manifest: String, body: &'static [u8]) -> Self {
        Self {
            manifest: Ok(manifest),
            body,
            downloads: RefCell::new(0),
        }
    }
}

impl Net for FakeNet {
    fn get_text(&self, _: &str) -> Result<String, String> {
        self.manifest.clone()
    }
    fn download(&self, _: &str, dest: &Path) -> Result<(), String> {
        *self.downloads.borrow_mut() += 1;
        std::fs::write(dest, self.body).map_err(|e| e.to_string())
    }
}

// Versions

#[test]
fn a_version_has_three_numbers() {
    assert_eq!(v("0.2.1"), Version(0, 2, 1));
    assert_eq!(v("v1.0.0"), Version(1, 0, 0));
    assert_eq!(v(" 1.0.0\n"), Version(1, 0, 0));
}

#[test]
fn a_malformed_version_is_refused() {
    for bad in ["", "1", "1.2", "1.2.3.4", "a.b.c", "1.2.-3", "1..3"] {
        assert!(Version::parse(bad).is_none(), "{bad:?}");
    }
}

#[test]
fn versions_compare_by_number_not_by_text() {
    assert!(v("0.10.0") > v("0.9.0"));
    assert!(v("1.0.0") > v("0.99.99"));
    assert_eq!(v("0.1.0").to_string(), "0.1.0");
}

// Manifest

#[test]
fn a_manifest_is_read() {
    let m = Manifest::parse(&manifest_json("0.2.0", ABC_SHA, Some("0.1.5"))).unwrap();
    assert_eq!(m.version, v("0.2.0"));
    assert_eq!(m.url, url("0.2.0"));
    assert_eq!(m.sha256, ABC_SHA);
    assert_eq!(m.min_version, Some(v("0.1.5")));
}

#[test]
fn the_minimum_version_is_optional() {
    let m = Manifest::parse(&manifest_json("0.2.0", ABC_SHA, None)).unwrap();
    assert_eq!(m.min_version, None);
    let no_key = format!(
        r#"{{"version":"0.2.0","url":"{}","sha256":"{ABC_SHA}"}}"#,
        url("0.2.0")
    );
    assert_eq!(Manifest::parse(&no_key).unwrap().min_version, None);
}

#[test]
fn the_hash_is_read_in_lower_case() {
    let upper = ABC_SHA.to_uppercase();
    let m = Manifest::parse(&manifest_json("0.2.0", &upper, None)).unwrap();
    assert_eq!(m.sha256, ABC_SHA);
}

#[test]
fn a_broken_manifest_is_refused() {
    let good = manifest_json("0.2.0", ABC_SHA, None);
    let bad = [
        "".to_string(),
        "not json".to_string(),
        "{}".to_string(),
        good.replace("0.2.0\",\"url", "x\",\"url"),
        manifest_json("0.2.0", "abc", None),
        manifest_json("0.2.0", &"g".repeat(64), None),
        manifest_json("0.2.0", ABC_SHA, Some("nope")),
    ];
    for text in bad {
        assert!(Manifest::parse(&text).is_err(), "{text}");
    }
}

#[test]
fn an_installer_outside_the_release_page_is_refused() {
    let good = manifest_json("0.2.0", ABC_SHA, None);
    for other in [
        "https://evil.example/premiere-ecoute-player-0.2.0-setup.exe",
        "http://github.com/mjanv/premiere-ecoute/releases/download/v0.2.0/setup.exe",
        "https://github.com/mjanv/other/releases/download/v0.2.0/setup.exe",
        "https://github.com/mjanv/premiere-ecoute/releases/download/../../x.exe",
    ] {
        let text = good.replace(&url("0.2.0"), other);
        assert!(Manifest::parse(&text).is_err(), "{other}");
    }
}

// Decisions

fn manifest(version: &str, min: Option<&str>) -> Manifest {
    Manifest::parse(&manifest_json(version, ABC_SHA, min)).unwrap()
}

#[test]
fn only_a_newer_version_is_an_update() {
    assert_eq!(
        verdict(&v("0.1.0"), &manifest("0.1.0", None)),
        Verdict::Current
    );
    assert_eq!(
        verdict(&v("0.2.0"), &manifest("0.1.0", None)),
        Verdict::Current
    );
    assert_eq!(
        verdict(&v("0.1.0"), &manifest("0.2.0", None)),
        Verdict::Available
    );
}

#[test]
fn a_version_below_the_minimum_must_update() {
    assert_eq!(
        verdict(&v("0.1.0"), &manifest("0.3.0", Some("0.2.0"))),
        Verdict::Required
    );
    assert_eq!(
        verdict(&v("0.2.0"), &manifest("0.3.0", Some("0.2.0"))),
        Verdict::Available
    );
}

#[test]
fn an_update_waits_for_the_session_to_end() {
    assert!(!may_apply(Verdict::Available, true));
    assert!(may_apply(Verdict::Available, false));
}

#[test]
fn a_required_update_does_not_wait() {
    assert!(may_apply(Verdict::Required, true));
}

#[test]
fn nothing_is_applied_when_current() {
    assert!(!may_apply(Verdict::Current, false));
}

// Hash

#[test]
fn a_file_is_hashed_in_hex() {
    let dir = temp_dir("hash");
    let file = dir.join("abc");
    std::fs::write(&file, b"abc").unwrap();
    assert_eq!(sha256_of(&file).unwrap(), ABC_SHA);
}

// Installed or portable

#[test]
fn only_an_installed_exe_updates_itself() {
    let dir = temp_dir("installed");
    let exe = dir.join("premiere-ecoute-player.exe");
    assert!(!is_installed(&exe), "portable: no uninstaller beside it");
    std::fs::write(dir.join("uninstall.exe"), b"").unwrap();
    assert!(is_installed(&exe));
}

// Staging

#[test]
fn a_newer_installer_is_downloaded_checked_and_kept() {
    let dir = temp_dir("stage");
    let net = FakeNet::new(manifest_json("0.2.0", ABC_SHA, None), b"abc");

    let staged = stage(&net, "https://x/player/latest.json", &v("0.1.0"), &dir)
        .unwrap()
        .unwrap();

    assert_eq!(staged.version, v("0.2.0"));
    assert_eq!(staged.verdict, Verdict::Available);
    assert_eq!(staged.path, dir.join("setup-0.2.0.exe"));
    assert_eq!(std::fs::read(&staged.path).unwrap(), b"abc");
    assert!(!dir.join("setup-0.2.0.exe.part").exists());
}

#[test]
fn nothing_is_downloaded_when_up_to_date() {
    let dir = temp_dir("current");
    let net = FakeNet::new(manifest_json("0.1.0", ABC_SHA, None), b"abc");

    let staged = stage(&net, "u", &v("0.1.0"), &dir).unwrap();

    assert!(staged.is_none());
    assert_eq!(*net.downloads.borrow(), 0);
}

#[test]
fn an_installer_with_the_wrong_hash_is_thrown_away() {
    let dir = temp_dir("tampered");
    let net = FakeNet::new(manifest_json("0.2.0", ABC_SHA, None), b"something else");

    let error = stage(&net, "u", &v("0.1.0"), &dir).unwrap_err();

    assert!(error.contains("hash"), "{error}");
    assert!(!dir.join("setup-0.2.0.exe").exists());
    assert!(!dir.join("setup-0.2.0.exe.part").exists());
}

#[test]
fn a_verified_installer_is_not_downloaded_twice() {
    let dir = temp_dir("again");
    let net = FakeNet::new(manifest_json("0.2.0", ABC_SHA, None), b"abc");

    stage(&net, "u", &v("0.1.0"), &dir).unwrap();
    let again = stage(&net, "u", &v("0.1.0"), &dir).unwrap().unwrap();

    assert_eq!(*net.downloads.borrow(), 1);
    assert_eq!(again.path, dir.join("setup-0.2.0.exe"));
}

#[test]
fn a_damaged_leftover_is_downloaded_again() {
    let dir = temp_dir("damaged");
    std::fs::write(dir.join("setup-0.2.0.exe"), b"half").unwrap();
    let net = FakeNet::new(manifest_json("0.2.0", ABC_SHA, None), b"abc");

    let staged = stage(&net, "u", &v("0.1.0"), &dir).unwrap().unwrap();

    assert_eq!(*net.downloads.borrow(), 1);
    assert_eq!(std::fs::read(staged.path).unwrap(), b"abc");
}

#[test]
fn a_required_installer_is_marked_so() {
    let dir = temp_dir("required");
    let net = FakeNet::new(manifest_json("0.3.0", ABC_SHA, Some("0.2.0")), b"abc");

    let staged = stage(&net, "u", &v("0.1.0"), &dir).unwrap().unwrap();

    assert_eq!(staged.verdict, Verdict::Required);
}

#[test]
fn an_unreachable_server_is_an_error_not_a_panic() {
    let dir = temp_dir("offline");
    let mut net = FakeNet::new(String::new(), b"");
    net.manifest = Err("connection refused".into());

    assert!(stage(&net, "u", &v("0.1.0"), &dir).is_err());
}

#[test]
fn old_installers_are_swept_but_the_kept_one_stays() {
    let dir = temp_dir("sweep");
    for name in [
        "setup-0.1.5.exe",
        "setup-0.2.0.exe",
        "setup-0.2.0.exe.part",
        "player.log",
    ] {
        std::fs::write(dir.join(name), b"x").unwrap();
    }

    sweep(&dir, Some(&dir.join("setup-0.2.0.exe")));

    assert!(!dir.join("setup-0.1.5.exe").exists());
    assert!(!dir.join("setup-0.2.0.exe.part").exists());
    assert!(dir.join("setup-0.2.0.exe").exists());
    assert!(dir.join("player.log").exists(), "only installers are swept");
}

#[test]
fn the_installer_runs_silently() {
    assert_eq!(INSTALLER_ARGS, ["/S"]);
}

// A manifest that can never be satisfied must not loop

#[test]
fn a_minimum_above_the_shipped_version_does_not_force_a_loop() {
    // MIN_VERSION typo: min 0.5.0 but the installer is 0.2.0. Once on 0.2.0 there is nothing newer.
    assert_eq!(
        verdict(&v("0.2.0"), &manifest("0.2.0", Some("0.5.0"))),
        Verdict::Current
    );
    assert_eq!(
        verdict(&v("0.1.0"), &manifest("0.2.0", Some("0.5.0"))),
        Verdict::Required
    );
}

#[test]
fn an_installer_must_be_named_after_the_manifest_version() {
    // The v0.2.0 installer declared as 9.9.9 would loop (and downgrade).
    let text = manifest_json("9.9.9", ABC_SHA, None).replace(&url("9.9.9"), &url("0.2.0"));
    assert!(Manifest::parse(&text).is_err());
}

#[test]
fn the_release_tag_in_the_url_is_plain() {
    let good = manifest_json("0.2.0", ABC_SHA, None);
    for tag in [
        "v0.2.0%2e%2e",
        "v0.2.0/x",
        "v0.2.0\\x",
        "v 0.2",
        "",
        "v0.2.0?x=1",
    ] {
        let other = format!("{URL_PREFIX}{tag}/premiere-ecoute-player-0.2.0-setup.exe");
        let text = good.replace(&url("0.2.0"), &other);
        assert!(Manifest::parse(&text).is_err(), "{tag:?}");
    }
    let tagged = format!("{URL_PREFIX}v0.2.0-rc.1/premiere-ecoute-player-0.2.0-setup.exe");
    let text = good.replace(&url("0.2.0"), &tagged);
    assert!(
        Manifest::parse(&text).is_ok(),
        "a pre-release tag is a plain tag"
    );
}

#[test]
fn an_install_is_attempted_twice_at_most_per_version() {
    let dir = temp_dir("attempts");
    assert!(attempt_allowed(&dir, &v("0.2.0")));
    record_attempt(&dir, &v("0.2.0"));
    assert!(attempt_allowed(&dir, &v("0.2.0")), "one retry is allowed");
    record_attempt(&dir, &v("0.2.0"));
    assert!(!attempt_allowed(&dir, &v("0.2.0")));
    assert!(
        attempt_allowed(&dir, &v("0.2.1")),
        "a newer version starts afresh"
    );
}

#[test]
fn a_garbled_attempts_file_allows_the_install() {
    let dir = temp_dir("attempts-garbled");
    std::fs::write(dir.join("attempts.txt"), "???").unwrap();
    assert!(attempt_allowed(&dir, &v("0.2.0")));
}

// What is staged

#[test]
fn a_staged_installer_is_checked_again_before_it_runs() {
    let dir = temp_dir("intact");
    let net = FakeNet::new(manifest_json("0.2.0", ABC_SHA, None), b"abc");
    let staged = stage(&net, "u", &v("0.1.0"), &dir).unwrap().unwrap();
    assert!(intact(&staged));

    std::fs::write(&staged.path, b"swapped").unwrap();
    assert!(!intact(&staged));
    std::fs::remove_file(&staged.path).unwrap();
    assert!(!intact(&staged), "gone counts as not intact");
}

fn staged(version: &str) -> Staged {
    Staged {
        version: v(version),
        path: PathBuf::from(format!("setup-{version}.exe")),
        sha256: ABC_SHA.into(),
        verdict: Verdict::Available,
    }
}

#[test]
fn a_newer_check_replaces_what_is_staged() {
    let next = next_staged(Ok(Some(staged("0.3.0"))), Some(staged("0.2.0")));
    assert_eq!(next.unwrap().version, v("0.3.0"));
}

#[test]
fn a_check_that_finds_nothing_drops_what_is_staged() {
    assert!(next_staged(Ok(None), Some(staged("0.2.0"))).is_none());
}

#[test]
fn a_failed_check_keeps_what_is_staged() {
    let next = next_staged(Err("offline".into()), Some(staged("0.2.0")));
    assert_eq!(next.unwrap().version, v("0.2.0"));
}

// The session

#[test]
fn a_session_is_remembered_until_the_server_says_it_is_over() {
    note_session(true);
    assert!(session_held());
    // A lost link says nothing: nothing here clears it.
    assert!(session_held());
    note_session(false);
    assert!(!session_held());
}
