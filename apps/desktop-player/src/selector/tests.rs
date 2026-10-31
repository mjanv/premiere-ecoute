use super::*;
use std::cell::Cell;
use std::rc::Rc;

struct Named(String);

impl Backend for Named {
    fn snapshot(&mut self) -> Result<Snapshot, String> {
        Ok(Snapshot {
            title: self.0.clone(),
            ..Snapshot::default()
        })
    }
    fn toggle_play_pause(&mut self) -> Result<(), String> {
        Err(self.0.clone())
    }
    fn verifies_start(&self) -> bool {
        self.0 == "smtc"
    }
    fn next(&mut self) -> Result<(), String> {
        Err(self.0.clone())
    }
    fn previous(&mut self) -> Result<(), String> {
        Err(self.0.clone())
    }
    fn set_volume(&mut self, _: f32) -> Result<(), String> {
        Err(self.0.clone())
    }
    fn play_uri(&mut self, _: &str) -> Result<(), String> {
        Err(self.0.clone())
    }
}

#[test]
fn the_backend_is_built_again_only_when_the_choice_changes() {
    static CHANGED: AtomicU64 = AtomicU64::new(0);
    let builds = Rc::new(Cell::new(0));
    let counter = builds.clone();
    let mut selector = Selector::new(&CHANGED, move || {
        counter.set(counter.get() + 1);
        Box::new(Named(format!("build {}", counter.get()))) as Box<dyn Backend>
    });
    assert_eq!(selector.snapshot().unwrap().title, "build 1");
    assert_eq!(selector.snapshot().unwrap().title, "build 1");
    assert_eq!(selector.next(), Err("build 1".into()));
    CHANGED.fetch_add(1, Ordering::Relaxed);
    assert_eq!(selector.snapshot().unwrap().title, "build 2");
    assert_eq!(selector.snapshot().unwrap().title, "build 2");
    assert_eq!(builds.get(), 2);
}
