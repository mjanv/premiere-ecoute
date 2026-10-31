//! Spotify Soloist, the official headless Spotify Connect client, as an opt-in `Backend` next to
//! `smtc.rs`. The player starts `soloist.exe`, talks to its local WebSocket API and folds its
//! events into a `Snapshot`. Unlike SMTC it gives the real track URI, the exact length, seek,
//! shuffle, repeat and volume, and plays exactly the URI it is asked for.
//!
//! See docs/plans/SOLOIST.md at the monorepo root and
//! https://developer.spotify.com/documentation/soloist.

pub mod cover;
pub mod daemon;
#[cfg(windows)]
pub mod process;
pub mod protocol;
pub mod settings;
pub mod socket;
pub mod state;

use crate::player::{Backend, Repeat, Snapshot};
use cover::Covers;
use daemon::Exit;
use protocol::{Event, Status};
use state::Live;
use std::sync::Mutex;
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

/// What Soloist is doing, for the Soloist window.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum Health {
    /// Launched, its WebSocket not open or not answered yet.
    #[default]
    Starting,
    /// Running, waiting to be picked in Spotify's device list.
    NotPaired,
    Ready,
    /// Not running: it could not start or it crashed, and it is started again shortly.
    Stopped,
    /// The build is too old to run (exit code 10).
    Expired,
}

/// The last `Health` a running Soloist backend saw. Written by the player loop, read by the window.
static HEALTH: Mutex<Health> = Mutex::new(Health::Starting);

pub fn published_health() -> Health {
    *crate::player::lock(&HEALTH)
}

/// How long a control command waits for Soloist's `command_result` (or `error`).
const CONFIRM: Duration = Duration::from_secs(3);
/// First pause before starting Soloist again; doubles up to `RESTART_MAX`.
const RESTART_MIN: Duration = Duration::from_secs(1);
const RESTART_MAX: Duration = Duration::from_secs(60);

/// The local WebSocket to Soloist.
pub trait Socket {
    fn send(&mut self, text: &str) -> Result<(), String>;
    /// The next frame, waiting at most `wait`; `None` when nothing came.
    fn recv(&mut self, wait: Duration) -> Result<Option<String>, String>;
}

/// A running `soloist.exe`.
pub trait Running {
    /// How it ended, once it has.
    fn exit(&mut self) -> Option<Exit>;
    /// Its WebSocket; `None` while it has not written where it listens yet.
    fn connect(&mut self) -> Result<Option<Box<dyn Socket>>, String>;
}

pub trait Launcher {
    fn launch(&mut self) -> Result<Box<dyn Running>, String>;
}

pub trait Clock {
    fn now(&self) -> Instant;
    /// Unix epoch milliseconds: Soloist stamps positions with this clock.
    fn wall_ms(&self) -> u64;
}

pub struct SystemClock;

impl Clock for SystemClock {
    fn now(&self) -> Instant {
        Instant::now()
    }

    fn wall_ms(&self) -> u64 {
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .map_or(0, |d| d.as_millis() as u64)
    }
}

pub struct Soloist<L: Launcher, C: Clock> {
    launcher: L,
    clock: C,
    daemon: Option<Box<dyn Running>>,
    socket: Option<Box<dyn Socket>>,
    live: Live,
    covers: Covers,
    /// Set once Soloist cannot run again (expired build): every look fails with it.
    fatal: Option<String>,
    /// When to try starting it again, after a failed start or a crash.
    retry_at: Option<Instant>,
    restart_delay: Duration,
    /// Why it is not running, repeated until the next try.
    down_because: String,
    health: Health,
}

impl<L: Launcher, C: Clock> Soloist<L, C> {
    pub fn new(launcher: L, clock: C) -> Self {
        Self {
            launcher,
            clock,
            daemon: None,
            socket: None,
            live: Live::default(),
            covers: Covers::default(),
            fatal: None,
            retry_at: None,
            restart_delay: RESTART_MIN,
            down_because: String::new(),
            health: Health::Starting,
        }
    }

    #[cfg(test)]
    pub fn health(&self) -> Health {
        self.health
    }

    /// What Soloist is doing now, from what this backend holds.
    fn judge(&self) -> Health {
        if self.fatal.is_some() {
            Health::Expired
        } else if self.daemon.is_none() {
            Health::Stopped
        } else if self.socket.is_none() || !self.live.known() {
            Health::Starting
        } else if !self.live.logged_in() {
            Health::NotPaired
        } else {
            Health::Ready
        }
    }

    fn look(&mut self) -> Result<Snapshot, String> {
        self.ensure()?;
        self.drain()?;
        if self.live.logged_in() {
            self.restart_delay = RESTART_MIN;
        }
        let mut snapshot = self.live.snapshot(self.clock.wall_ms());
        if let Some(error) = snapshot.error.take() {
            return Err(error);
        }
        snapshot.artwork = self.covers.artwork_for(self.live.cover());
        Ok(snapshot)
    }

    fn back_off(&mut self, because: String) {
        self.down_because = because;
        self.retry_at = Some(self.clock.now() + self.restart_delay);
        self.restart_delay = (self.restart_delay * 2).min(RESTART_MAX);
    }

    fn lose_socket(&mut self) {
        self.socket = None;
        self.live = Live::default();
    }

    fn apply(&mut self, frame: &str) -> Option<Event> {
        match protocol::parse(frame) {
            Ok(event) => {
                self.live.apply(event.clone(), self.clock.wall_ms());
                Some(event)
            }
            Err(e) => {
                crate::log::warn(format!("soloist: unreadable frame skipped: {e}"));
                None
            }
        }
    }

    /// Starts Soloist and opens its socket as needed; `Err` says why it is not usable yet.
    fn ensure(&mut self) -> Result<(), String> {
        if let Some(fatal) = &self.fatal {
            return Err(fatal.clone());
        }
        if let Some(exit) = self.daemon.as_mut().and_then(|d| d.exit()) {
            self.daemon = None;
            self.lose_socket();
            crate::log::warn(format!("soloist exited: {exit:?}"));
            if exit == Exit::Expired {
                let message = "This Soloist build has expired: download the new one from Spotify";
                self.fatal = Some(message.into());
                return Err(message.into());
            }
            let because = "Soloist stopped: starting it again".to_string();
            self.back_off(because.clone());
            return Err(because);
        }
        if self.daemon.is_none() {
            if self.retry_at.is_some_and(|at| self.clock.now() < at) {
                return Err(self.down_because.clone());
            }
            match self.launcher.launch() {
                Ok(daemon) => {
                    crate::log::info("soloist started");
                    self.daemon = Some(daemon);
                }
                Err(e) => {
                    crate::log::warn(format!("soloist did not start: {e}"));
                    let because = format!("Cannot start Soloist: {e}");
                    self.back_off(because.clone());
                    return Err(because);
                }
            }
        }
        if self.socket.is_none() {
            let daemon = self.daemon.as_mut().expect("started above");
            match daemon.connect()? {
                Some(socket) => self.socket = Some(socket),
                None => return Err("Starting Soloist".into()),
            }
        }
        Ok(())
    }

    /// Reads every frame already there.
    fn drain(&mut self) -> Result<(), String> {
        loop {
            let Some(socket) = self.socket.as_mut() else {
                return Ok(());
            };
            match socket.recv(Duration::ZERO) {
                Ok(Some(frame)) => {
                    self.apply(&frame);
                }
                Ok(None) => return Ok(()),
                Err(e) => {
                    crate::log::warn(format!("soloist socket lost: {e}"));
                    self.lose_socket();
                    return Err("Starting Soloist: reconnecting".into());
                }
            }
        }
    }

    /// Sends a control command and waits until Soloist dispatched or refused it.
    fn command(&mut self, text: &str) -> Result<(), String> {
        if !self.live.logged_in() {
            return Err("Soloist is not ready".into());
        }
        let socket = self.socket.as_mut().ok_or("Soloist is not ready")?;
        if let Err(e) = socket.send(text) {
            self.lose_socket();
            return Err(format!("Soloist did not get the command: {e}"));
        }
        let deadline = self.clock.now() + CONFIRM;
        loop {
            let left = deadline.saturating_duration_since(self.clock.now());
            if left.is_zero() {
                return Err("Soloist did not answer".into());
            }
            let socket = self.socket.as_mut().ok_or("Soloist is not ready")?;
            match socket.recv(left) {
                Ok(Some(frame)) => match self.apply(&frame) {
                    Some(Event::CommandResult(_)) => return Ok(()),
                    Some(Event::Error(message)) => return Err(message),
                    _ => {}
                },
                Ok(None) => {}
                Err(e) => {
                    self.lose_socket();
                    return Err(format!("Soloist did not answer: {e}"));
                }
            }
        }
    }
}

impl<L: Launcher, C: Clock> Backend for Soloist<L, C> {
    fn snapshot(&mut self) -> Result<Snapshot, String> {
        let result = self.look();
        self.health = self.judge();
        *crate::player::lock(&HEALTH) = self.health;
        result
    }

    fn toggle_play_pause(&mut self) -> Result<(), String> {
        match self.live.status() {
            Status::Playing | Status::Buffering => self.pause(),
            Status::Paused | Status::Idle => self.play(),
        }
    }

    fn pause(&mut self) -> Result<(), String> {
        self.command(&protocol::simple("pause"))
    }

    fn pause_is_idempotent(&self) -> bool {
        true
    }

    fn verifies_start(&self) -> bool {
        false
    }

    fn gave_up(&self) -> bool {
        self.fatal.is_some()
    }

    fn set_shuffle(&mut self, on: bool) -> Result<(), String> {
        self.command(&protocol::set_shuffle(on))
    }

    fn set_repeat(&mut self, repeat: Repeat) -> Result<(), String> {
        let [first, second] = protocol::set_repeat(repeat);
        self.command(&first)?;
        self.command(&second)
    }

    fn play(&mut self) -> Result<(), String> {
        self.command(&protocol::play(None))
    }

    fn seek(&mut self, to: Duration) -> Result<(), String> {
        self.command(&protocol::seek(to))
    }

    fn next(&mut self) -> Result<(), String> {
        self.command(&protocol::simple("skip_next"))
    }

    fn previous(&mut self) -> Result<(), String> {
        self.command(&protocol::simple("skip_prev"))
    }

    fn set_volume(&mut self, volume: f32) -> Result<(), String> {
        self.command(&protocol::set_volume(volume))
    }

    /// Soloist plays exactly this URI from its start, on itself once it is the active device.
    fn play_uri(&mut self, uri: &str) -> Result<(), String> {
        if !self.live.is_active() {
            self.command(&protocol::simple("activate"))?;
        }
        self.command(&protocol::play(Some(uri)))
    }
}

#[cfg(test)]
mod tests;
