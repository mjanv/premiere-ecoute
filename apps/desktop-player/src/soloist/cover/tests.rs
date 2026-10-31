use super::*;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::time::Instant;

/// A 1x1 PNG.
const PNG: &[u8] = &[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
    0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0xF8, 0xCF, 0xC0, 0xF0,
    0x1F, 0x00, 0x05, 0x00, 0x01, 0xFF, 0x89, 0x99, 0x3D, 0x1D, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45,
    0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];

static FETCHES: AtomicUsize = AtomicUsize::new(0);

fn counting(_: &str) -> Option<Artwork> {
    FETCHES.fetch_add(1, Ordering::SeqCst);
    Artwork::from_bytes(PNG.to_vec())
}

fn wait_for(covers: &mut Covers, url: Option<&str>) -> Option<Artwork> {
    let start = Instant::now();
    while start.elapsed() < Duration::from_secs(2) {
        if let Some(art) = covers.artwork_for(url) {
            return Some(art);
        }
        std::thread::sleep(Duration::from_millis(5));
    }
    None
}

#[test]
fn a_cover_is_downloaded_once_per_url_and_dropped_when_the_url_changes() {
    let mut covers = Covers::with_fetch(counting);
    let before = FETCHES.load(Ordering::SeqCst);
    assert!(wait_for(&mut covers, Some("https://i.scdn.co/a")).is_some());
    for _ in 0..5 {
        assert!(covers.artwork_for(Some("https://i.scdn.co/a")).is_some());
    }
    assert_eq!(FETCHES.load(Ordering::SeqCst) - before, 1);
    assert!(covers.artwork_for(None).is_none());
}

fn never(_: &str) -> Option<Artwork> {
    panic!("must not be fetched")
}

#[test]
fn only_https_urls_are_fetched() {
    let mut covers = Covers::with_fetch(never);
    assert!(covers.artwork_for(Some("http://i.scdn.co/a")).is_none());
    assert!(covers.artwork_for(Some("file:///C:/x.png")).is_none());
}

fn failing(_: &str) -> Option<Artwork> {
    None
}

#[test]
fn a_failed_download_is_no_cover_not_an_error() {
    let mut covers = Covers::with_fetch(failing);
    assert!(wait_for(&mut covers, Some("https://i.scdn.co/a")).is_none());
}
