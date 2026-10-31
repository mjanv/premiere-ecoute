//! Runs one backend and moves to another, for good, once the first gives up (`Backend::gave_up`):
//! Soloist first, SMTC when the Soloist build has expired. The second is only built when needed.

use crate::player::{Backend, Repeat, Snapshot};
use std::time::Duration;

pub struct Fallback<A, B, F> {
    first: Option<A>,
    second: Option<B>,
    make: Option<F>,
}

impl<A: Backend, B: Backend, F: FnOnce() -> B> Fallback<A, B, F> {
    pub fn new(first: A, make: F) -> Self {
        Self {
            first: Some(first),
            second: None,
            make: Some(make),
        }
    }

    /// The backend to use now, switching once the first gave up.
    fn current(&mut self) -> &mut dyn Backend {
        if self.first.as_ref().is_some_and(|f| f.gave_up()) {
            self.first = None;
            crate::log::warn("backend gave up: falling back to the next one");
        }
        if self.first.is_none() && self.second.is_none() {
            let make = self.make.take().expect("built once");
            self.second = Some(make());
        }
        match (&mut self.first, &mut self.second) {
            (Some(first), _) => first,
            (None, Some(second)) => second,
            (None, None) => unreachable!("built above"),
        }
    }

    fn current_ref(&self) -> Option<&dyn Backend> {
        match (&self.first, &self.second) {
            (Some(first), _) if !first.gave_up() => Some(first),
            (_, Some(second)) => Some(second),
            _ => None,
        }
    }
}

impl<A: Backend, B: Backend, F: FnOnce() -> B> Backend for Fallback<A, B, F> {
    fn snapshot(&mut self) -> Result<Snapshot, String> {
        self.current().snapshot()
    }
    fn toggle_play_pause(&mut self) -> Result<(), String> {
        self.current().toggle_play_pause()
    }
    fn pause(&mut self) -> Result<(), String> {
        self.current().pause()
    }
    fn verifies_start(&self) -> bool {
        self.current_ref().is_some_and(|b| b.verifies_start())
    }
    fn set_shuffle(&mut self, on: bool) -> Result<(), String> {
        self.current().set_shuffle(on)
    }
    fn set_repeat(&mut self, repeat: Repeat) -> Result<(), String> {
        self.current().set_repeat(repeat)
    }
    fn play(&mut self) -> Result<(), String> {
        self.current().play()
    }
    fn seek(&mut self, to: Duration) -> Result<(), String> {
        self.current().seek(to)
    }
    fn pause_is_idempotent(&self) -> bool {
        self.current_ref().is_some_and(|b| b.pause_is_idempotent())
    }
    fn next(&mut self) -> Result<(), String> {
        self.current().next()
    }
    fn previous(&mut self) -> Result<(), String> {
        self.current().previous()
    }
    fn set_volume(&mut self, volume: f32) -> Result<(), String> {
        self.current().set_volume(volume)
    }
    fn play_uri(&mut self, uri: &str) -> Result<(), String> {
        self.current().play_uri(uri)
    }
}

#[cfg(test)]
mod tests;
