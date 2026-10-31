use super::*;
use crate::player::Playback;
use serde_json::{Value, json};
use std::cell::{Cell, RefCell};
use std::collections::VecDeque;
use std::rc::Rc;

/// What the fake Soloist saw and will say, shared between the test and the fakes.
#[derive(Default)]
struct World {
    launches: Cell<u32>,
    fail_launch: Cell<bool>,
    /// The exit the running daemon reports, once.
    exit: Cell<Option<Exit>>,
    /// `connect` answers "not yet" this many times before opening the socket.
    connect_after: Cell<u32>,
    inbox: RefCell<VecDeque<String>>,
    /// Replies queued when a command is sent: name -> frames.
    replies: RefCell<Vec<(String, Vec<Value>)>>,
    sent: RefCell<Vec<Value>>,
    socket_broken: Cell<bool>,
    /// Milliseconds since the test started.
    clock: Cell<u64>,
}

impl World {
    fn push(&self, frame: Value) {
        self.inbox.borrow_mut().push_back(frame.to_string());
    }

    /// When `command` is sent, Soloist answers with `frames`.
    fn on(&self, command: &str, frames: Vec<Value>) {
        self.replies
            .borrow_mut()
            .push((command.to_string(), frames));
    }

    fn commands(&self) -> Vec<String> {
        self.sent
            .borrow()
            .iter()
            .map(|c| c["command"].as_str().unwrap().to_string())
            .collect()
    }
}

struct FakeSocket(Rc<World>);

impl Socket for FakeSocket {
    fn send(&mut self, text: &str) -> Result<(), String> {
        if self.0.socket_broken.get() {
            return Err("broken".into());
        }
        let value: Value = serde_json::from_str(text).unwrap();
        let name = value["command"].as_str().unwrap().to_string();
        self.0.sent.borrow_mut().push(value);
        let mut replies = self.0.replies.borrow_mut();
        if let Some(i) = replies.iter().position(|(n, _)| *n == name) {
            let (_, frames) = replies.remove(i);
            for frame in frames {
                self.0.push(frame);
            }
        }
        Ok(())
    }

    fn recv(&mut self, wait: Duration) -> Result<Option<String>, String> {
        if self.0.socket_broken.get() {
            return Err("broken".into());
        }
        match self.0.inbox.borrow_mut().pop_front() {
            Some(frame) => Ok(Some(frame)),
            None => {
                self.0
                    .clock
                    .set(self.0.clock.get() + wait.as_millis() as u64);
                Ok(None)
            }
        }
    }
}

struct FakeDaemon(Rc<World>);

impl Running for FakeDaemon {
    fn exit(&mut self) -> Option<Exit> {
        self.0.exit.take()
    }

    fn connect(&mut self) -> Result<Option<Box<dyn Socket>>, String> {
        let left = self.0.connect_after.get();
        if left > 0 {
            self.0.connect_after.set(left - 1);
            return Ok(None);
        }
        self.0.socket_broken.set(false);
        Ok(Some(Box::new(FakeSocket(self.0.clone()))))
    }
}

struct FakeLauncher(Rc<World>);

impl Launcher for FakeLauncher {
    fn launch(&mut self) -> Result<Box<dyn Running>, String> {
        self.0.launches.set(self.0.launches.get() + 1);
        if self.0.fail_launch.get() {
            return Err("soloist.exe not found".into());
        }
        Ok(Box::new(FakeDaemon(self.0.clone())))
    }
}

struct FakeClock {
    world: Rc<World>,
    start: Instant,
}

impl Clock for FakeClock {
    fn now(&self) -> Instant {
        self.start + Duration::from_millis(self.world.clock.get())
    }

    fn wall_ms(&self) -> u64 {
        1_000_000 + self.world.clock.get()
    }
}

fn advance(world: &World, by: Duration) {
    world.clock.set(world.clock.get() + by.as_millis() as u64);
}

fn soloist() -> (Soloist<FakeLauncher, FakeClock>, Rc<World>) {
    let world = Rc::new(World::default());
    let backend = Soloist::new(
        FakeLauncher(world.clone()),
        FakeClock {
            world: world.clone(),
            start: Instant::now(),
        },
    );
    (backend, world)
}

fn auth(logged_in: bool, is_active: bool) -> Value {
    json!({"type": "auth_state", "logged_in": logged_in, "is_active": is_active, "device_name": "Premiere Ecoute"})
}

fn state(status: &str, uri: &str) -> Value {
    json!({
        "type": "playback_state",
        "status": status,
        "item": {
            "uri": uri,
            "entity_type": "track",
            "decorations": {
                "identity": {"name": "Song"},
                "playback": {"duration_ms": 200_000}
            }
        },
        "position": {"position_ms": 1_000, "timestamp_ms": 1_000_000, "speed": 1.0},
        "volume": 50,
        "options": {"shuffle": false, "repeat": "off"}
    })
}

fn ok(command: &str) -> Value {
    json!({"type": "command_result", "command": command})
}

/// Started, connected, paired and active, playing `spotify:track:a`.
fn ready() -> (Soloist<FakeLauncher, FakeClock>, Rc<World>) {
    let (mut backend, world) = soloist();
    world.push(auth(true, true));
    world.push(state("playing", "spotify:track:a"));
    let snap = backend.snapshot().unwrap();
    assert!(snap.can_control());
    (backend, world)
}

#[test]
fn the_first_look_starts_soloist_and_reads_what_it_says() {
    let (mut backend, world) = soloist();
    world.push(auth(true, true));
    world.push(state("playing", "spotify:track:a"));
    let snap = backend.snapshot().unwrap();
    assert_eq!(world.launches.get(), 1);
    assert!(snap.running);
    assert_eq!(snap.uri.as_deref(), Some("spotify:track:a"));
    assert_eq!(snap.length, Duration::from_secs(200));
    assert_eq!(snap.volume, Some(0.5));
    // Later looks reuse the same process.
    backend.snapshot().unwrap();
    assert_eq!(world.launches.get(), 1);
}

#[test]
fn while_the_websocket_is_not_up_yet_it_says_soloist_is_starting() {
    let (mut backend, world) = soloist();
    world.connect_after.set(2);
    let error = backend.snapshot().unwrap_err();
    assert!(error.contains("Starting"), "{error}");
    backend.snapshot().unwrap_err();
    world.push(auth(true, true));
    assert!(backend.snapshot().unwrap().running);
}

#[test]
fn a_missing_executable_is_an_error_retried_later_not_at_every_look() {
    let (mut backend, world) = soloist();
    world.fail_launch.set(true);
    let error = backend.snapshot().unwrap_err();
    assert!(error.contains("soloist.exe not found"), "{error}");
    assert_eq!(backend.snapshot().unwrap_err(), error);
    assert_eq!(world.launches.get(), 1);
    advance(&world, Duration::from_secs(2));
    world.fail_launch.set(false);
    world.push(auth(true, true));
    assert!(backend.snapshot().unwrap().running);
    assert_eq!(world.launches.get(), 2);
}

#[test]
fn a_crashed_soloist_is_started_again_after_a_pause() {
    let (mut backend, world) = ready();
    world.exit.set(Some(Exit::Stopped(Some(1))));
    let error = backend.snapshot().unwrap_err();
    assert!(error.contains("stopped"), "{error}");
    assert_eq!(world.launches.get(), 1);
    advance(&world, Duration::from_secs(2));
    world.push(auth(true, true));
    assert!(backend.snapshot().unwrap().running);
    assert_eq!(world.launches.get(), 2);
}

#[test]
fn an_expired_build_gives_up_for_good() {
    let (mut backend, world) = ready();
    world.exit.set(Some(Exit::Expired));
    let error = backend.snapshot().unwrap_err();
    assert!(error.contains("expired"), "{error}");
    assert!(backend.gave_up());
    advance(&world, Duration::from_secs(3600));
    backend.snapshot().unwrap_err();
    assert_eq!(world.launches.get(), 1);
}

#[test]
fn a_broken_websocket_is_reopened_and_what_it_said_is_forgotten() {
    let (mut backend, world) = ready();
    world.socket_broken.set(true);
    let error = backend.snapshot().unwrap_err();
    assert!(error.contains("Starting"), "{error}");
    world.push(auth(true, true));
    let snap = backend.snapshot().unwrap();
    assert!(snap.running);
    assert_eq!(snap.uri, None);
    assert_eq!(world.launches.get(), 1);
}

#[test]
fn frames_it_cannot_read_are_skipped() {
    let (mut backend, world) = soloist();
    world.inbox.borrow_mut().push_back("garbage".into());
    world.push(auth(true, true));
    assert!(backend.snapshot().unwrap().running);
}

#[test]
fn a_command_is_done_once_soloist_dispatched_it() {
    let (mut backend, world) = ready();
    world.on("pause", vec![ok("pause")]);
    assert_eq!(backend.pause(), Ok(()));
    assert_eq!(world.commands(), ["pause"]);
}

#[test]
fn a_command_soloist_refuses_fails_with_its_message() {
    let (mut backend, world) = ready();
    world.on(
        "skip_next",
        vec![json!({"type": "error", "message": "nothing to skip to"})],
    );
    assert_eq!(backend.next(), Err("nothing to skip to".into()));
}

#[test]
fn a_command_without_an_answer_fails_after_a_while() {
    let (mut backend, world) = ready();
    let error = backend.previous().unwrap_err();
    assert!(error.contains("did not answer"), "{error}");
    assert_eq!(world.commands(), ["skip_prev"]);
}

#[test]
fn events_that_arrive_while_waiting_for_the_answer_are_kept() {
    let (mut backend, world) = ready();
    world.on(
        "pause",
        vec![
            json!({"type": "playback_changed", "status": "paused"}),
            ok("pause"),
        ],
    );
    backend.pause().unwrap();
    assert_eq!(backend.snapshot().unwrap().playback, Playback::Paused);
}

#[test]
fn commands_need_a_paired_soloist() {
    let (mut backend, world) = soloist();
    world.push(auth(false, false));
    backend.snapshot().unwrap_err();
    assert!(backend.pause().is_err());
    assert!(world.commands().is_empty());
}

#[test]
fn play_uri_takes_the_device_over_first_when_another_one_plays() {
    let (mut backend, world) = soloist();
    world.push(auth(true, false));
    backend.snapshot().unwrap();
    world.on("activate", vec![ok("activate")]);
    world.on("play", vec![ok("play")]);
    backend
        .play_uri("spotify:track:6rqhFgbbKwnb9MLmUQDhG6")
        .unwrap();
    assert_eq!(world.commands(), ["activate", "play"]);
    assert_eq!(
        world.sent.borrow()[1]["uri"],
        json!("spotify:track:6rqhFgbbKwnb9MLmUQDhG6")
    );
}

#[test]
fn play_uri_on_the_active_device_is_one_command() {
    let (mut backend, world) = ready();
    world.on("play", vec![ok("play")]);
    backend.play_uri("spotify:track:x").unwrap();
    assert_eq!(world.commands(), ["play"]);
}

#[test]
fn the_toggle_pauses_what_plays_and_resumes_the_rest() {
    let (mut backend, world) = ready();
    world.on("pause", vec![ok("pause")]);
    backend.toggle_play_pause().unwrap();
    world.push(json!({"type": "playback_changed", "status": "paused"}));
    backend.snapshot().unwrap();
    world.on("play", vec![ok("play")]);
    backend.toggle_play_pause().unwrap();
    assert_eq!(world.commands(), ["pause", "play"]);
    assert_eq!(world.sent.borrow()[1].get("uri"), None);
}

#[test]
fn repeat_is_two_commands_and_fails_when_either_does() {
    let (mut backend, world) = ready();
    world.on("set_repeat_track", vec![ok("set_repeat_track")]);
    world.on("set_repeat_context", vec![ok("set_repeat_context")]);
    backend.set_repeat(Repeat::None).unwrap();
    assert_eq!(world.commands(), ["set_repeat_track", "set_repeat_context"]);
}

#[test]
fn soloist_is_exact_so_it_needs_no_start_repair_and_pausing_is_safe_to_repeat() {
    let (backend, _) = soloist();
    assert!(!backend.verifies_start());
    assert!(backend.pause_is_idempotent());
}

#[test]
fn health_follows_what_soloist_is_doing() {
    let (mut backend, world) = soloist();
    world.connect_after.set(1);
    backend.snapshot().unwrap_err();
    assert_eq!(backend.health(), Health::Starting);
    world.push(auth(false, false));
    backend.snapshot().unwrap_err();
    assert_eq!(backend.health(), Health::NotPaired);
    world.push(auth(true, true));
    backend.snapshot().unwrap();
    assert_eq!(backend.health(), Health::Ready);
    world.exit.set(Some(Exit::Stopped(Some(1))));
    backend.snapshot().unwrap_err();
    assert_eq!(backend.health(), Health::Stopped);
    advance(&world, Duration::from_secs(2));
    world.exit.set(Some(Exit::Expired));
    world.push(auth(true, true));
    backend.snapshot().unwrap();
    backend.snapshot().unwrap_err();
    assert_eq!(backend.health(), Health::Expired);
}

#[test]
fn a_soloist_that_cannot_start_is_stopped() {
    let (mut backend, world) = soloist();
    world.fail_launch.set(true);
    backend.snapshot().unwrap_err();
    assert_eq!(backend.health(), Health::Stopped);
}
