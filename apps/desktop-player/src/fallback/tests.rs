use super::*;
use std::cell::Cell;
use std::rc::Rc;

/// A backend that names itself in every snapshot and command reply.
struct Named {
    name: &'static str,
    gave_up: Rc<Cell<bool>>,
}

impl Backend for Named {
    fn snapshot(&mut self) -> Result<Snapshot, String> {
        Ok(Snapshot {
            title: self.name.into(),
            ..Snapshot::default()
        })
    }
    fn toggle_play_pause(&mut self) -> Result<(), String> {
        Err(self.name.into())
    }
    fn pause(&mut self) -> Result<(), String> {
        Err(self.name.into())
    }
    fn verifies_start(&self) -> bool {
        self.name == "smtc"
    }
    fn gave_up(&self) -> bool {
        self.gave_up.get()
    }
    fn next(&mut self) -> Result<(), String> {
        Err(self.name.into())
    }
    fn previous(&mut self) -> Result<(), String> {
        Err(self.name.into())
    }
    fn set_volume(&mut self, _: f32) -> Result<(), String> {
        Err(self.name.into())
    }
    fn play_uri(&mut self, _: &str) -> Result<(), String> {
        Err(self.name.into())
    }
}

type Pair = Fallback<Named, Named, Box<dyn FnOnce() -> Named>>;

fn pair() -> (Pair, Rc<Cell<bool>>, Rc<Cell<u32>>) {
    let gave_up = Rc::new(Cell::new(false));
    let built = Rc::new(Cell::new(0));
    let counter = built.clone();
    let make: Box<dyn FnOnce() -> Named> = Box::new(move || {
        counter.set(counter.get() + 1);
        Named {
            name: "smtc",
            gave_up: Rc::new(Cell::new(false)),
        }
    });
    let fallback: Pair = Fallback::new(
        Named {
            name: "soloist",
            gave_up: gave_up.clone(),
        },
        make,
    );
    (fallback, gave_up, built)
}

#[test]
fn the_first_backend_is_used_while_it_works_and_the_second_is_not_even_built() {
    let (mut backend, _, built) = pair();
    assert_eq!(backend.snapshot().unwrap().title, "soloist");
    assert_eq!(backend.next(), Err("soloist".into()));
    assert!(!backend.verifies_start());
    assert_eq!(built.get(), 0);
}

#[test]
fn once_the_first_gives_up_everything_goes_to_the_second_for_good() {
    let (mut backend, gave_up, built) = pair();
    backend.snapshot().unwrap();
    gave_up.set(true);
    assert_eq!(backend.snapshot().unwrap().title, "smtc");
    assert_eq!(backend.pause(), Err("smtc".into()));
    assert_eq!(backend.play_uri("spotify:track:x"), Err("smtc".into()));
    assert!(backend.verifies_start());
    gave_up.set(false);
    assert_eq!(backend.snapshot().unwrap().title, "smtc");
    assert_eq!(built.get(), 1);
}
