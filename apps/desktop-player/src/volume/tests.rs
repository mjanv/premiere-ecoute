use super::*;

#[test]
fn only_the_spotify_executable_is_matched() {
    assert!(is_spotify_exe(
        r"C:\Users\me\AppData\Roaming\Spotify\Spotify.exe"
    ));
    assert!(is_spotify_exe(r"c:\program files\spotify\SPOTIFY.EXE"));
    assert!(!is_spotify_exe(r"C:\tools\notspotify.exe"));
    assert!(!is_spotify_exe(r"C:\Windows\explorer.exe"));
    assert!(!is_spotify_exe("spotify.exe"));
    assert!(!is_spotify_exe(""));
}

/// Read-only: with no Spotify audio session, no audio device (CI) or Spotify playing, it answers
/// without panicking, and a volume is always a fraction.
#[test]
fn reading_the_volume_never_panics_and_stays_a_fraction() {
    if let Ok(Some(v)) = get() {
        assert!((0.0..=1.0).contains(&v), "{v}");
    }
}

#[test]
fn the_soloist_source_matches_soloist_only() {
    assert!(is_exe_of(
        r"C:\Users\me\AppData\Local\premiere-ecoute-player\soloist\soloist.exe",
        Source::Soloist
    ));
    assert!(!is_exe_of(r"C:\Spotify\Spotify.exe", Source::Soloist));
    assert!(!is_exe_of(r"C:\tools\notsoloist.exe", Source::Soloist));
    assert!(is_exe_of(r"C:\Spotify\Spotify.exe", Source::Spotify));
}
