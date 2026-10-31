//! The backend the streamer chose (SMTC, or Soloist), built again whenever the choice changes in
//! the window, without restarting the player loop.

use crate::player::{Backend, Repeat, Snapshot};
use std::sync::atomic::{AtomicU64, Ordering};
use std::time::Duration;

/// Bumped by the window when the streamer turns Soloist on or off.
static CHANGED: AtomicU64 = AtomicU64::new(0);

pub fn changed() -> &'static AtomicU64 {
    &CHANGED
}

pub struct Selector<F> {
    changed: &'static AtomicU64,
    seen: u64,
    build: F,
    current: Box<dyn Backend>,
}

impl<F: FnMut() -> Box<dyn Backend>> Selector<F> {
    pub fn new(changed: &'static AtomicU64, mut build: F) -> Self {
        Self {
            changed,
            seen: changed.load(Ordering::Relaxed),
            current: build(),
            build,
        }
    }
}

impl<F: FnMut() -> Box<dyn Backend>> Backend for Selector<F> {
    fn snapshot(&mut self) -> Result<Snapshot, String> {
        let now = self.changed.load(Ordering::Relaxed);
        if now != self.seen {
            self.seen = now;
            crate::log::info("player choice changed: switching backend");
            // The old one goes first: a Soloist being replaced stops before another starts.
            self.current = Box::new(Idle);
            self.current = (self.build)();
        }
        self.current.snapshot()
    }
    fn toggle_play_pause(&mut self) -> Result<(), String> {
        self.current.toggle_play_pause()
    }
    fn pause(&mut self) -> Result<(), String> {
        self.current.pause()
    }
    fn verifies_start(&self) -> bool {
        self.current.verifies_start()
    }
    fn set_shuffle(&mut self, on: bool) -> Result<(), String> {
        self.current.set_shuffle(on)
    }
    fn set_repeat(&mut self, repeat: Repeat) -> Result<(), String> {
        self.current.set_repeat(repeat)
    }
    fn play(&mut self) -> Result<(), String> {
        self.current.play()
    }
    fn seek(&mut self, to: Duration) -> Result<(), String> {
        self.current.seek(to)
    }
    fn pause_is_idempotent(&self) -> bool {
        self.current.pause_is_idempotent()
    }
    fn gave_up(&self) -> bool {
        self.current.gave_up()
    }
    fn next(&mut self) -> Result<(), String> {
        self.current.next()
    }
    fn previous(&mut self) -> Result<(), String> {
        self.current.previous()
    }
    fn set_volume(&mut self, volume: f32) -> Result<(), String> {
        self.current.set_volume(volume)
    }
    fn play_uri(&mut self, uri: &str) -> Result<(), String> {
        self.current.play_uri(uri)
    }
}

/// Stands in for a moment while the next backend is built.
struct Idle;

impl Backend for Idle {
    fn snapshot(&mut self) -> Result<Snapshot, String> {
        Ok(Snapshot::not_running())
    }
    fn toggle_play_pause(&mut self) -> Result<(), String> {
        Err("switching player".into())
    }
    fn next(&mut self) -> Result<(), String> {
        Err("switching player".into())
    }
    fn previous(&mut self) -> Result<(), String> {
        Err("switching player".into())
    }
    fn set_volume(&mut self, _: f32) -> Result<(), String> {
        Err("switching player".into())
    }
    fn play_uri(&mut self, _: &str) -> Result<(), String> {
        Err("switching player".into())
    }
}

#[cfg(test)]
mod tests;
