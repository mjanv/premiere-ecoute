//! Self-update of an installed player.
//!
//! The server redirects `/player/latest.json` to the manifest of the latest GitHub release:
//! `{"version", "url", "sha256", "min_version"}`. A newer version is downloaded in the background
//! to `%LOCALAPPDATA%\premiere-ecoute-player\update\`, checked against the manifest's hash, then
//! run silently (`/S`, per-user: no UAC) once no listening session is running, and the player quits.
//! The installer replaces the exe and starts the player again (`installer/installer.nsi`).
//!
//! Builds are not code-signed, so trust rests on HTTPS to the server and to GitHub, and on the
//! installer's URL having to be under this repository's release downloads (`URL_PREFIX`).
//! A `min_version` above the running version makes the update required: it does not wait for the
//! session to end (the backend would refuse an outdated player anyway). An ordinary update waits for
//! the server to say no session is running, and a lost link does not say that (`note_session`).
//! An installer is started at most twice per version (`attempts.txt`), so a manifest that can never
//! be satisfied cannot make the player reinstall itself in a loop.
//!
//! Only an installed copy updates itself (an `uninstall.exe` beside the exe): the portable zip, and
//! `dev-server` / `dev-tools` builds, never do.

use sha2::{Digest, Sha256};
use std::fmt;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

/// The only place an installer may be downloaded from.
const URL_PREFIX: &str = "https://github.com/mjanv/premiere-ecoute/releases/download/";
const MAX_ATTEMPTS: u32 = 2;
const INSTALLER_ARGS: [&str; 1] = ["/S"];
const MAX_MANIFEST: u64 = 16 * 1024;
const MAX_INSTALLER: u64 = 100 * 1024 * 1024;
/// Let the player link up before using the network for anything else.
const FIRST_CHECK: Duration = Duration::from_secs(45);
const CHECK_EVERY: Duration = Duration::from_secs(6 * 3600);
/// How often a downloaded update looks at whether the session is over.
const POLL: Duration = Duration::from_secs(30);

static QUIT: AtomicBool = AtomicBool::new(false);
static SESSION_HELD: AtomicBool = AtomicBool::new(false);

/// The server's last word on whether the streamer has a session (prepared or running). Only the
/// server's `session` event moves it: a dropped link must not look like the end of a session.
pub fn note_session(busy: bool) {
    SESSION_HELD.store(busy, Ordering::Relaxed);
}

pub fn session_held() -> bool {
    SESSION_HELD.load(Ordering::Relaxed)
}

/// True once an installer was started: the window must close so the exe can be replaced.
pub fn quit_requested() -> bool {
    QUIT.load(Ordering::Relaxed)
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
pub struct Version(u64, u64, u64);

impl Version {
    /// `1.2.3`, with an optional leading `v`.
    pub fn parse(text: &str) -> Option<Self> {
        let text = text.trim();
        let mut parts = text.strip_prefix('v').unwrap_or(text).split('.');
        let mut number = || parts.next()?.parse::<u64>().ok();
        let version = Self(number()?, number()?, number()?);
        parts.next().is_none().then_some(version)
    }
}

impl fmt::Display for Version {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}.{}.{}", self.0, self.1, self.2)
    }
}

/// `<URL_PREFIX><tag>/premiere-ecoute-player-<version>-setup.exe`, with a plain tag. Naming the
/// installer after the manifest's version stops an old installer from being declared as a newer one.
fn is_release_url(url: &str, version: &Version) -> bool {
    let Some((tag, file)) = url.strip_prefix(URL_PREFIX).and_then(|r| r.split_once('/')) else {
        return false;
    };
    let plain = |c: char| c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | '-');
    !tag.is_empty()
        && !tag.contains("..")
        && tag.chars().all(plain)
        && file == format!("premiere-ecoute-player-{version}-setup.exe")
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Manifest {
    pub version: Version,
    pub url: String,
    pub sha256: String,
    pub min_version: Option<Version>,
}

impl Manifest {
    pub fn parse(text: &str) -> Result<Self, String> {
        let json: serde_json::Value =
            serde_json::from_str(text).map_err(|e| format!("manifest is not JSON: {e}"))?;
        let field = |key: &str| json.get(key).and_then(|v| v.as_str());
        let version = field("version")
            .and_then(Version::parse)
            .ok_or("manifest has no valid version")?;
        let url = field("url").ok_or("manifest has no url")?;
        if !is_release_url(url, &version) {
            return Err(format!(
                "installer url is not this version's release: {url}"
            ));
        }
        let sha256 = field("sha256")
            .map(str::to_ascii_lowercase)
            .filter(|h| h.len() == 64 && h.bytes().all(|b| b.is_ascii_hexdigit()))
            .ok_or("manifest has no valid sha256")?;
        let min_version = match json.get("min_version") {
            None | Some(serde_json::Value::Null) => None,
            Some(v) => Some(
                v.as_str()
                    .and_then(Version::parse)
                    .ok_or("manifest min_version is not a version")?,
            ),
        };
        Ok(Self {
            version,
            url: url.to_string(),
            sha256,
            min_version,
        })
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Verdict {
    Current,
    Available,
    Required,
}

pub fn verdict(current: &Version, manifest: &Manifest) -> Verdict {
    // Never newer than the installer on offer: a minimum above it cannot be met, and chasing it
    // would reinstall the same version forever.
    if *current >= manifest.version {
        Verdict::Current
    } else if manifest.min_version.is_some_and(|min| *current < min) {
        Verdict::Required
    } else {
        Verdict::Available
    }
}

/// A listening session is never interrupted for an ordinary update.
pub fn may_apply(verdict: Verdict, session_running: bool) -> bool {
    match verdict {
        Verdict::Current => false,
        Verdict::Available => !session_running,
        Verdict::Required => true,
    }
}

pub fn sha256_of(path: &Path) -> std::io::Result<String> {
    let mut file = std::fs::File::open(path)?;
    let mut hasher = Sha256::new();
    let mut chunk = [0u8; 64 * 1024];
    loop {
        let n = file.read(&mut chunk)?;
        if n == 0 {
            break;
        }
        hasher.update(&chunk[..n]);
    }
    Ok(hasher
        .finalize()
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect())
}

/// The installer writes `uninstall.exe` beside the exe; a portable copy has none.
pub fn is_installed(exe: &Path) -> bool {
    exe.parent()
        .is_some_and(|dir| dir.join("uninstall.exe").is_file())
}

pub trait Net {
    fn get_text(&self, url: &str) -> Result<String, String>;
    fn download(&self, url: &str, dest: &Path) -> Result<(), String>;
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Staged {
    pub version: Version,
    pub path: PathBuf,
    pub sha256: String,
    pub verdict: Verdict,
}

/// The installer on disk is still the one that was verified (it may wait hours for a session to end).
pub fn intact(staged: &Staged) -> bool {
    sha256_of(&staged.path).is_ok_and(|hash| hash == staged.sha256)
}

/// What stays staged after a check: the newer installer, nothing when the manifest has nothing
/// newer, and the same one when the check itself failed.
pub fn next_staged(
    check: Result<Option<Staged>, String>,
    previous: Option<Staged>,
) -> Option<Staged> {
    match check {
        Ok(found) => found,
        Err(_) => previous,
    }
}

const ATTEMPTS_FILE: &str = "attempts.txt";

fn read_attempts(dir: &Path) -> Option<(Version, u32)> {
    let text = std::fs::read_to_string(dir.join(ATTEMPTS_FILE)).ok()?;
    let (version, count) = text.trim().split_once(' ')?;
    Some((Version::parse(version)?, count.parse().ok()?))
}

/// False once this version's installer was started `MAX_ATTEMPTS` times and the player still runs
/// an older one. An unreadable record allows the install.
pub fn attempt_allowed(dir: &Path, version: &Version) -> bool {
    match read_attempts(dir) {
        Some((tried, count)) if tried == *version => count < MAX_ATTEMPTS,
        _ => true,
    }
}

/// Written before the installer starts: the player quits right after.
pub fn record_attempt(dir: &Path, version: &Version) {
    let count = match read_attempts(dir) {
        Some((tried, count)) if tried == *version => count + 1,
        _ => 1,
    };
    let _ = std::fs::create_dir_all(dir);
    let _ = std::fs::write(dir.join(ATTEMPTS_FILE), format!("{version} {count}"));
}

fn is_installer_file(name: &str) -> bool {
    name.starts_with("setup-") && (name.ends_with(".exe") || name.ends_with(".exe.part"))
}

/// Deletes downloaded installers other than `keep`. Anything else in the folder stays.
pub fn sweep(dir: &Path, keep: Option<&Path>) {
    let Ok(entries) = std::fs::read_dir(dir) else {
        return;
    };
    for entry in entries.flatten() {
        let path = entry.path();
        let is_installer = path
            .file_name()
            .and_then(|n| n.to_str())
            .is_some_and(is_installer_file);
        if is_installer && Some(path.as_path()) != keep {
            let _ = std::fs::remove_file(path);
        }
    }
}

/// Fetches the manifest and, when it is newer than `current`, leaves a verified installer in `dir`.
/// `Ok(None)` means up to date.
pub fn stage(
    net: &dyn Net,
    manifest_url: &str,
    current: &Version,
    dir: &Path,
) -> Result<Option<Staged>, String> {
    let manifest = Manifest::parse(&net.get_text(manifest_url)?)?;
    let verdict = verdict(current, &manifest);
    if verdict == Verdict::Current {
        return Ok(None);
    }
    std::fs::create_dir_all(dir).map_err(|e| format!("cannot create {}: {e}", dir.display()))?;
    let path = dir.join(format!("setup-{}.exe", manifest.version));
    let staged = Staged {
        version: manifest.version,
        path: path.clone(),
        sha256: manifest.sha256.clone(),
        verdict,
    };
    if sha256_of(&path).is_ok_and(|hash| hash == manifest.sha256) {
        return Ok(Some(staged));
    }
    let part = dir.join(format!("setup-{}.exe.part", manifest.version));
    let _ = std::fs::remove_file(&part);
    if let Err(e) = net.download(&manifest.url, &part) {
        let _ = std::fs::remove_file(&part);
        return Err(e);
    }
    if !sha256_of(&part).is_ok_and(|hash| hash == manifest.sha256) {
        let _ = std::fs::remove_file(&part);
        return Err("the downloaded installer does not match the manifest's hash".into());
    }
    std::fs::rename(&part, &path).map_err(|e| format!("cannot keep the installer: {e}"))?;
    Ok(Some(staged))
}

/// The real network: redirects are followed (the server and GitHub both redirect), sizes are bounded.
struct UreqNet {
    text: ureq::Agent,
    file: ureq::Agent,
}

impl UreqNet {
    fn new() -> Self {
        let agent = |timeout, https_only| {
            ureq::Agent::config_builder()
                .timeout_global(Some(timeout))
                .https_only(https_only)
                .build()
                .into()
        };
        Self {
            // A server on this PC may be plain http (development); the installer never is.
            text: agent(Duration::from_secs(15), false),
            file: agent(Duration::from_secs(10 * 60), true),
        }
    }
}

impl Net for UreqNet {
    fn get_text(&self, url: &str) -> Result<String, String> {
        let mut response = self.text.get(url).call().map_err(|e| e.to_string())?;
        response
            .body_mut()
            .with_config()
            .limit(MAX_MANIFEST)
            .read_to_string()
            .map_err(|e| e.to_string())
    }

    fn download(&self, url: &str, dest: &Path) -> Result<(), String> {
        let mut response = self.file.get(url).call().map_err(|e| e.to_string())?;
        let mut reader = response
            .body_mut()
            .with_config()
            .limit(MAX_INSTALLER)
            .reader();
        let mut file = std::fs::File::create(dest).map_err(|e| e.to_string())?;
        std::io::copy(&mut reader, &mut file).map_err(|e| e.to_string())?;
        Ok(())
    }
}

fn dir() -> Option<PathBuf> {
    std::env::var_os("LOCALAPPDATA").map(|d| {
        PathBuf::from(d)
            .join("premiere-ecoute-player")
            .join("update")
    })
}

/// Detached, so the installer outlives this process: the exe cannot be replaced while it runs.
#[cfg(windows)]
fn launch(installer: &Path) -> std::io::Result<()> {
    use std::os::windows::process::CommandExt;
    const DETACHED_PROCESS: u32 = 0x0000_0008;
    const CREATE_NEW_PROCESS_GROUP: u32 = 0x0000_0200;
    std::process::Command::new(installer)
        .args(INSTALLER_ARGS)
        .creation_flags(DETACHED_PROCESS | CREATE_NEW_PROCESS_GROUP)
        .spawn()
        .map(|_| ())
}

#[cfg(not(windows))]
fn launch(_: &Path) -> std::io::Result<()> {
    Err(std::io::Error::other("updates need Windows"))
}

/// Starts the background check when this is an installed, non-development build.
/// `base_url` is the player's server, as `remote::Settings` resolved it.
pub fn start(base_url: &str) {
    if cfg!(any(feature = "dev-server", feature = "dev-tools")) {
        return;
    }
    let installed = std::env::current_exe().is_ok_and(|exe| is_installed(&exe));
    if !installed {
        crate::log::info("update: not an installed copy, no self-update");
        return;
    }
    let Some(current) = Version::parse(env!("CARGO_PKG_VERSION")) else {
        crate::log::warn("update: the app's own version is not x.y.z, no self-update");
        return;
    };
    let Some(dir) = dir() else {
        return;
    };
    let manifest_url = format!("{base_url}/player/latest.json");
    std::thread::spawn(move || run(&UreqNet::new(), &manifest_url, &current, &dir));
}

fn run(net: &dyn Net, manifest_url: &str, current: &Version, dir: &Path) {
    std::thread::sleep(FIRST_CHECK);
    let mut staged: Option<Staged> = None;
    let mut last_check: Option<Instant> = None;
    loop {
        // Keep checking while something is staged: a later version may be required.
        if last_check.is_none_or(|t| t.elapsed() >= CHECK_EVERY) {
            last_check = Some(Instant::now());
            let check = stage(net, manifest_url, current, dir);
            match &check {
                Ok(Some(found)) if staged.as_ref().map(|s| s.version) != Some(found.version) => {
                    crate::log::info(format!("update: {} downloaded and verified", found.version));
                }
                Err(e) => crate::log::warn(format!("update: check failed: {e}")),
                _ => {}
            }
            staged = next_staged(check, staged.take());
            sweep(dir, staged.as_ref().map(|s| s.path.as_path()));
        }
        if let Some(found) = &staged {
            // A lost link is not the end of a session: only the server's word counts.
            let busy = crate::player::session_running().load(Ordering::Relaxed) || session_held();
            if may_apply(found.verdict, busy) {
                if !attempt_allowed(dir, &found.version) {
                    crate::log::warn(format!(
                        "update: {} was started {MAX_ATTEMPTS} times and the player still runs {current}: giving up on it",
                        found.version
                    ));
                    staged = None;
                } else if !intact(found) {
                    crate::log::warn(
                        "update: the downloaded installer changed on disk, fetching it again",
                    );
                    let _ = std::fs::remove_file(&found.path);
                    staged = None;
                    last_check = None;
                } else {
                    record_attempt(dir, &found.version);
                    match launch(&found.path) {
                        Ok(()) => {
                            crate::log::info(format!("update: installing {}", found.version));
                            QUIT.store(true, Ordering::Relaxed);
                            return;
                        }
                        Err(e) => {
                            crate::log::warn(format!("update: cannot start the installer: {e}"));
                            staged = None;
                        }
                    }
                }
            }
        }
        std::thread::sleep(POLL);
    }
}

#[cfg(test)]
mod tests;
