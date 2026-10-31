# UI design

![Ready](ui/playing.png)

![Waiting for Spotify](ui/waiting.png)

![Action needed](ui/attention.png)

![Local only](ui/local-only.png)

The window is a companion to a listening session, not a player. It sits next to a stream, and its job is to make the streamer **confident about the link**: one glance says whether the session will work, and if not, what to fix. The music controls are still there, small, because they are handy, but they are not the point.

## Layout

A compact card of a fixed size (400 by 770, not resizable): every block has a fixed height, so a bigger window would only add empty space. From top to bottom:

1. **The verdict**: a beacon and a headline in the status light's colour (`READY`, `WAITING`, `ACTION NEEDED`, `LOCAL ONLY`), with one line naming the first thing to fix (`Spotify: not running. Open Spotify`).
2. **The checklist** (the signals): four rows, one per thing that has to be true, each with a glyph (tick, dots, cross, dash), what is checked and what is true now.
3. **The listening session**: its own section between two separators, see below.
4. **Now playing**: the cover, the title in the poster face (up to two lines), the artist, and the album in full (up to two lines, so a long album name is readable).
5. **The minute ruler** with the elapsed and total time, and **the live waveform**.
6. **Transport and volume** on one row.
7. **The footer**, one fixed row, two entries, each opening its settings window. On the left, a menu says what plays the music, `Spotify` or `Soloist`, and opens upwards with a check on the current one; when Soloist is chosen, a gear next to it opens the **Soloist window** (choosing Soloist without a saved key opens it too). On the right, a dot in the link's colour and the server's host (`premiere-ecoute.fr`, or `Local only`) open the **Server window**. Signing in, out, and changing the server happen there; the verdict still says when something is needed (`Server: sign in again`).

The settings windows share `src/ui/settings.rs`: a fixed neutral palette, a title with a status pill, then rows (label, value on one line with a note under it, actions on the right).

The Server window (440 by 250, `src/ui/server.rs`): Address (the host, with what goes wrong as a note: offline and when it retries, an error; Change opens the address field with Connect, Disconnect stops the link and forgets the saved address, the credential of the server is kept; with no server the field is shown), and Account (`Signed in` and Sign out, `Signed out` and Sign in, `Waiting for the browser` and Cancel). What it says is `server::model` (pure, tested), from the link and the server.

The Soloist window (400 by 300, `src/ui/soloist.rs`) is a settings dialog, not a second player: a fixed neutral palette whatever the cover, the title `Soloist` with a status pill (`Ready`, `Not paired`, `Starting`, `Stopped`, `Expired`, `Set up` when the key or `soloist.exe` is missing, grey `Not in use` when Spotify is chosen), then one row per thing Soloist needs, label on the left, value with a note under it, action on the right: API key (`Saved` with Replace and Forget, which goes back to Spotify; or the masked field and Save), Program (`soloist.exe`, `Build expires in 88 days` from Soloist's own log, in the warning colour under 14 days; Open folder), Pairing (paired, or what to do). Below: Get Soloist (the download page). What it says is `soloist::model` (pure, tested), from the choice, the key, `soloist.exe`, the days left (`daemon::days_left`) and `soloist::Health`, which the Soloist backend publishes at every look (`soloist::published_health`). Previews do not run the player loop, so a previewed Soloist window always says `Starting`. Closing the main window quits, even with the Soloist window open.

## The checklist

| Row | Ok | Waiting | Bad | Off |
|---|---|---|---|---|
| Server | `Linked` | `Connecting`, `Waiting for the browser` | `Offline, retry in 12 s`, `Sign in again`, `Error: …` | `Not linked` |
| Spotify | `Playing`, `Paused`, `Stopped` | `Not running. Open Spotify` | `Can't read it: …` | |
| Data | `Sent 3s, heard 2s`: a snapshot left lately and the server replied to it (`Sent 3s` alone for an older server that does not reply) | `Waiting for the first send` | `Nothing sent for 8s`, `Sent 3s, not heard for 9s` | `Waiting for the server` |
| Commands | `next, ok 18s`: the last command and how it ended | | `next, failed 4s` | `None received yet` |

`Data` is the proof that information flows, both ways when the server replies to snapshots: the backend gives up on a player that stays silent for 5 s and goes back to polling Spotify, so more than 5 s without a snapshot is Bad, and the light cannot be green. `Commands` is information only: it never decides the verdict, so one refused command does not turn a working link red.

The rules live in `src/status.rs` (pure and tested). A test checks the light is green exactly when `Server`, `Spotify` and `Data` are all Ok, for every combination, so the window and the taskbar badge cannot disagree.

A planned row, "the server heard us" (an acknowledgement of snapshots), would go after `Data`. The window draws whatever rows it is given.

## The listening session

A section of its own between the signals and the player, closed by separators (no card, no coloured edge), because it answers a different question: not "does the link work" but "where is the streamer". It shows what the server last reported through the `session` event (no votes): a small label with the track position on the right, the state in the poster face, and what it is about on its own line, in full text colour, wrapping to two lines rather than being cut.

| Headline | Colour | Means | Line below |
|---|---|---|---|
| `RUNNING` | green | A session is running | `Album · Plantation Lullabies`, and `TRACK 4/10` on the right for an album or a playlist |
| `READY TO START` | amber | Prepared in the last two hours, not started | Same, without a position |
| `NO SESSION` | grey | The streamer has none | `Start one from the dashboard` |
| `UNKNOWN` | grey | The server has not answered yet, or the link is not live | `Waiting for the server` |

It is information only: it never decides the verdict (a working link with no session is still `READY`), and it is forgotten as soon as the link is not live, so an old answer is never shown as current. The rules are `session_view` in `src/status.rs`.

## Status colours

The light and the checklist use fixed green, amber, red and grey (`Light::rgb`), never the cover's palette: a green cover must not look like a green light. The same colours are on the taskbar badge and the tray icon (see below). Problems that are not link problems (a failed local command) use the palette's warning colour.

| Light | Meaning |
|---|---|
| Green | Linked to the server, sending, and Spotify is running |
| Amber | Signing in, connecting, retrying, nothing sent lately, or Spotify is not running |
| Red | Login rejected, server error, or the player cannot read Spotify |
| Grey | Local only |

Playing or paused does not change it. Minimizing the window hides it to the tray (no taskbar button); the tray icon is pinned to the visible tray at the first run, a left click restores the window and a right click offers Open and Quit. Nothing flashes.

## Palette comes from the cover

Every album gives the window a different look. `artwork.rs` takes the cover's dominant hue (a weighted hue histogram of a 32x32 thumbnail, ignoring dark and grey pixels), plus a second hue: the strongest bin at least 60 degrees away with at least 20% of the first's weight. `ui/palette.rs` turns that tint into seven colours:

| Role | Use |
|---|---|
| `bg`, `bg_end` | the window's top-to-bottom gradient: the cover's dominant hue to its second hue (a hue 50 degrees on when the cover has one colour), both very dark |
| `surface` | cover placeholder, very dark and slightly tinted |
| `ink`, `muted` | text, secondary text |
| `accent` | the play button, lit ruler ticks, links that are alive |
| `on_accent` | glyph on the accent |
| `warn` | problems; a fixed hue so it never blends into a cover |

Contrast is enforced by tests for every hue (text 12:1 on the background, accent and muted text at least 4.5:1, glyph on accent at least 4.5:1). A grey cover or no cover falls back to a neutral slate with a sodium amber accent.

## Type

- **Anton** (poster face, condensed) for the track title only, uppercase, at most two lines.
- **DM Mono** for everything else: credits, times, labels, the footer.

Both are SIL OFL fonts embedded from `assets/fonts/` (licences next to them). The monospace face gives times and counters stable widths.

## Signature: the minute ruler

The progress bar is a ruler. A tick per 5 s (wider steps on long tracks, never more than about 90 ticks), a long tick per minute, and the minute number under it. Played ticks light up in the accent; a needle marks the position. The spacing is real time, so the ruler shows the track's length at a glance. `ui/ruler.rs` computes the ticks.

## Live waveform

Under the ruler, a small box with a line that stays in place and moves with the sound, like an oscilloscope: Spotify's actual waveform of the last ~25 ms, redrawn about 30 times a second over a faint baseline. The track itself is unknown, so this is what plays now. Flat when paused. Spotify's audio only; see `docs/architecture.md`.

## Copy

Sentence case, plain verbs, no apologies, no separator characters between pieces of a phrase (use separate lines, elements or commas). Empty states say what to do ("Open Spotify on this PC. It shows up here as soon as it plays."). Command failures say what failed ("Last action failed: …").

## Looking at the UI without a backend or Spotify

The window reads `PLAYER_UI_PREVIEW` (comma separated) at startup, for development only:

- `connected`, `connecting`, `offline`, `unauthorized`, `failed`: fake backend states with a believable exchange. A previewed `connected` keeps sending, so it stays green.
- `no-session`, `preparing`: with `connected`, what the server says about the listening session (the default is a running album session on its fourth track).
- `connect`: open the Server window at start.
- `soloist`: open the Soloist window at start.
- `idle`: do not talk to Spotify; show the "Nothing playing" state.
- `sample`: do not talk to Spotify; show a playing track with long names, to check truncation and spacing (with a synthetic signal in the waveform).

`tools/shot.sh <exe> <out.png> [wait-seconds] [preview]` launches a built exe (a WSL path, copied to your Windows profile directory first) on Windows through WSL, captures its window and closes it. The mouse pointer is moved off the window first, so no hover state shows; `SHOT_CLICK=x,y` clicks at that point of the window before the capture (`SHOT_CLICK=75,745` opens the player menu, `SHOT_CLICK=153,745` the gear when Soloist is chosen). `SHOT_WINDOW=Soloist` captures the window of that title instead of the main one. Example:

```
tools/shot.sh target/x86_64-pc-windows-msvc/release/premiere-ecoute-player.exe /tmp/shot.png 6 connected
```

## Not done

- Seeking (clicking the ruler). The backend call (`TryChangePlaybackPositionAsync`) exists in SMTC; the ruler is display-only.
- Removing the tray icon if the process is killed (Windows drops the ghost on the next hover). The icon is added again when Explorer restarts (`TaskbarCreated`); that path is tested for its decisions and smoke-tested, not against a real Explorer restart.
- Light theme. The palette is always dark by design.
- Keyboard shortcuts and visible focus rings for the custom transport controls.
