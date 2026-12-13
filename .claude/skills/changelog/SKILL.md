---
name: changelog
description: Update the two changelogs from recent commits. CHANGELOG.md is the complete log for the project owner; priv/changelog/YYYY-MM.md feeds the public /changelog page for streamers and viewers. Use to process new commits, write or edit a month of the public changelog, or add details and media to a public entry.
---

# Changelog Skill

The project keeps two changelogs with different readers:

| | `CHANGELOG.md` | `priv/changelog/YYYY-MM.md` |
|---|---|---|
| Reader | Project owner | Streamers and viewers, on premiere-ecoute.fr/changelog |
| Content | Every meaningful change | Only what a streamer or viewer notices or can use |
| Source | Git commits | `CHANGELOG.md`, checked against the commits |

Update `CHANGELOG.md` first, then decide what goes public. **Not every `CHANGELOG.md` entry belongs on the public page**: the public changelog is a selection, rewritten for its readers, not a copy.

## CHANGELOG.md

The document is organized by **month sections** (newest at top, oldest at bottom):

```markdown
# Changelog

<!-- Last analyzed commit: d71db94 (2026-03-28) -->

## March 2026

* [Feature] Description of new capability
* [Improvement] Enhancement to existing feature
* [Fix] Bug resolution
* [Removed] Feature intentionally removed
```

**Key rules:**
- **Newest month at top**: latest analyzed commits appear first.
- **HTML comment at top**: the last analyzed commit hash and date, `<!-- Last analyzed commit: <hash> (<date>) -->`. Resume from the next commit after it, and update it each time.
- **Within each month**: Features → Improvements → Fixes → Removed (omit Internal/Skipped).

### Commit classification

| Category | Include? | Examples |
|----------|----------|----------|
| **Feature** | ✓ | New button, new API, new page |
| **Fix** | ✓ | Bug resolved, error handled |
| **Improvement** | ✓ | Performance, UX refinement, reliability |
| **Internal** | Only if significant | Refactoring, major dependency upgrade, new infrastructure |
| **Removed** | ✓ | Feature deleted, deprecated API removed |
| **Skipped** | ✗ | Typos, comments, translations-only, whitespace |

### Entry format

```
* [Category] One-sentence user-facing description of what changed and why it matters.
```

- ✓ `[Feature] Collection sessions: take two playlists and build a new one by choosing between pairs of tracks.`
- ✓ `[Fix] OAuth flash issue fixed: misleading error no longer appears during successful Twitch redirect.`
- ✗ `[Internal] Refactor handler registry with persistent_term` (too technical)
- ✗ `[Internal] Update Oban to v14` (too technical)

Write for the **project owner** (uses the app, doesn't read code).

### Process

1. **Find unprocessed commits**: `git log <last analyzed>..HEAD`.
2. **Analyze each commit**: `git show <hash> --stat`, then `git show <hash>` if the message is vague.
3. **Classify and write** one sentence per change, user-facing, impact not implementation.
4. **Deduplicate**: several commits building one feature make one entry.
5. **Announce progress**: print `✅ <hash> — <date> — <category> — <summary>` for each.
6. **Go public**: write or update the month's public file (below).

## Public changelog (`/changelog`)

### What goes public

Ask for each `CHANGELOG.md` entry: *would a streamer or a viewer notice this, or want to use it?* Keep it only if yes.

Keep:
- New features and pages they can open (Wrapped, replays page, session search).
- Visible changes to existing ones (overlay look, a new vote mode).
- Fixes for problems they actually hit (radio stopping, widget rendering differently in OBS).
- Performance they can feel ("Faster under load").

Leave out:
- Security fixes. Never describe a vulnerability publicly, even fixed.
- Admin, debug and internal tools (Spotify debug page, feature flag admin page, Grafana).
- Infrastructure, dependencies, CI, refactoring.
- Small display details and rare crashes few people saw.
- Something added and removed within the same period (the Spotify check at stream start shipped and was turned off a few weeks later).

A month can have few public items. Do not pad it.

The commit is the truth: a change goes in the month it was committed, even if it sits behind a feature flag. Do not check flags or guess release dates; when a feature opens is the owner's call.

### File format

One file per month, `priv/changelog/YYYY-MM.md`. The file name is the month's id and URL (`/changelog/2026-11`).

```
%{
  title: "November 2026",
  date: "2026-11-30"
}
---

* [Feature][Viewer] **Your Wrapped 2026** - Relive your year of votes as full-screen stories. Share it with a single link.
* [Improvement][Streamer][Viewer] **Faster under load** - Pages keep loading quickly when many people join a session at once.
* [Fix][Streamer] **The same widget in every OBS** - The single score widget stays sharp whatever fonts are installed.
```

Each bullet is parsed into a `PremiereEcoute.Changelog.Entry.Item` (`lib/premiere_ecoute_web/static/changelog.ex`):

- **Labels**, in any order: exactly one kind, `[Feature]`, `[Improvement]` or `[Fix]`, and one or both audiences, `[Streamer]`, `[Viewer]`. Use both audiences only when both really see the change.
- **`**Title** - text`** is required after the labels.
- A malformed bullet (no kind, two kinds, no audience, unknown label such as `[Everyone]`, missing title) **fails compilation** with the file and line. Items are sorted Feature → Improvement → Fix on the page, whatever the file order.

### How to write

- **Title**: 2 to 5 words saying what the reader gets, not what the code does.
  - ✓ "Chat votes become stars", "Find any session", "Rate the whole album"
  - ✗ "Star field hook", "Session list filters", "Album vote mode"
- **Text**: one or two sentences addressed to the reader ("your overlay", "your replays"). Say what they can do now.
  - ✓ "Every vote from chat lights up a star behind your overlay, and great votes shoot across the screen."
  - ✗ "The message pipeline broadcasts vote batches rendered by a canvas hook."
- **Facts only**: describe what the commit and the code support. Check details in the code (thresholds, dates, what a screen shows) instead of guessing. When unsure, say less.
- **Fixes**: describe the result, not the bug. ✓ "The radio page keeps showing what the streamer plays." ✗ "Fixed a crash in the radio worker."
- No jargon: no "LiveView", "OAuth", "Ecto", "webhook".

### Details, images and videos

Details are **optional**: most items have none, and the title plus text on the card are enough. Add details only when a change needs a long explanation the card cannot hold (how to get it, what is inside, a demo). They open in a modal from the card ("Read more"). Indent them by two spaces under the bullet; they are markdown, rendered to HTML at compile time:

```
* [Feature][Viewer] **Your Wrapped 2026** - Short text shown on the card.

  <video src="/images/changelog/2026-11-wrapped.webm" poster="/images/changelog/2026-11-wrapped.jpg" autoplay muted loop playsinline></video>

  A longer explanation.

  **What is inside**

  - A list item
```

- A bold line alone in its paragraph becomes a section heading.
- Images: `![Alt text](/images/changelog/2026-11-name.jpg)`. Raw HTML is allowed, for `<video>`.
- Media goes in `priv/static/images/changelog/YYYY-MM-<name>.{jpg,webm}`, under ~1 MB each.
- Record videos with the `browse` skill (Playwright `recordVideo`), on public pages or sample data only, never a real user's data. Trim and compress: `ffmpeg -ss <start> -i in.webm -c:v libvpx-vp9 -b:v 0 -crf 38 -an out.webm`. Posters as JPEG: `ffmpeg -ss <t> -i in.webm -frames:v 1 -q:v 4 out.jpg`.
- Never add details just to fill the modal or repeat the card text in more words.

### Editing a published month

- Edit the file directly: fix wording, reclassify, add or remove an item, add details later.
- The modal id comes from the month and the title (`2026-11-your-wrapped-2026`): changing a title changes it, which is fine since nothing links to it.
- Do not move an item to another month: it belongs to the month it shipped.

### Check

1. `mix compile` (a malformed bullet fails here).
2. `mix test test/premiere_ecoute_web/static test/premiere_ecoute_web/live/changelog`.
3. Look at `/changelog` with the `browse` skill: the cards, the filters, and any modal you added.
