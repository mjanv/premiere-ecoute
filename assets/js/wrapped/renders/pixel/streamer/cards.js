import { PALETTES, backdrop, brand, chars, chunky, cover, coverPalette, disc, score, span, stepped } from "../kit";
import { address, reels, rehearse, shout, stacked, typed } from "./loud";
import { qr } from "./qr";
import { sky } from "./sky";

// The cards of the Wrapped of a streamer: wide posters as big as the window, drawn in a frame 320 pixels of the
// grid wide and at least 170 high, centred in a wider window. Headings hold the top, the foot the bottom, and the body of a card is laid out for 180 rows
// then moved by `middle` to the middle of the height the window gives. Each scene draws one
// frame from the seconds since its card came up: `draw(screen, card, seconds, context)`, and says how long it
// lasts with `duration`. A card with `steps` is uncovered click after click: `context.step` counts them and
// `context.since` the seconds since the last one. It names what can be listened to on it, covers and titles, with `context.clickable`, giving the area to click. The hook writes the foot of every card, 10 pixels from the bottom.

export const COLS = 320;
export const ROWS = 170;

// How far the body of a card moves down from where it sits on a card 180 rows high. Never up: on a shorter
// card it would run into the headings.
const middle = (s) => Math.max(0, Math.round((s.h - 180) / 2));

// Long after anything that moves on arrival
const SETTLED = 60;

const MONTHS = [PALETTES.mint, PALETTES.sea, PALETTES.ember, PALETTES.plum];

const small = (pal, extra = {}) => ({ size: 3.8, mono: true, upper: true, spacing: 0.2, color: pal.hot, alpha: 0.72, ...extra });
const heading = (s, text, pal, t) => s.front.type(text.slice(0, chars(t, 0.1, 40)), 10, 12, { size: 10, weight: 700, color: pal.hot });
// A record turns in small jumps, like the records of the viewer Wrapped
const turn = (t) => Math.floor(t * 10) * 0.35;

// A cover sharpening from one block to its full mosaic, `since` seconds after it starts; then to the picture itself
// when the covers are asked sharp
function sharpen(s, covers, url, x, y, size, since, pal) {
  if (since < 0) return s.dither(x, y, size, size, null, pal.dim, 0.5);
  const res = [1, 2, 4, 8, 16, 64][Math.min(5, Math.floor(since / 0.12))];
  const picture = covers.sharp && res === 64 && covers.picture(url, size * s.unit);
  if (picture) return s.picture(picture, Math.round(x), Math.round(y), size);
  cover(s, covers, url, x, y, size, { res, pal });
}

// The colours of a cover: its average for the ground, its most vivid part for the light. The fallback until it loads.
export function tinted(covers, url, fallback) {
  const level = covers.level(url, 4);
  if (!level) return fallback;

  const cells = [];
  for (let i = 0; i < level.data.length; i += 4) cells.push([level.data[i], level.data[i + 1], level.data[i + 2]]);
  const vivid = (c) => (Math.max(...c) - Math.min(...c)) * (0.4 + Math.max(...c) / 255);
  const average = [0, 1, 2].map((k) => cells.reduce((sum, c) => sum + c[k], 0) / cells.length);
  const hex = (c) => `#${c.map((v) => Math.round(v).toString(16).padStart(2, "0")).join("")}`;

  return coverPalette([hex(average), hex(cells.reduce((best, c) => (vivid(c) > vivid(best) ? c : best)))], fallback);
}

// The ribbons behind the first cards, in the orange of the dither cards demo
const ribbonColors = (pal) => ({ paper: pal.bg, ink: [240, 74, 0], alt: [255, 154, 61] });

// --- Before the year: what the chat sees while the streamer gets ready. It waits to be moved on. ---------------

const waiting = {
  duration: Infinity,
  draw(s, card, t, { year }) {
    const pal = PALETTES.plum;
    backdrop(s, pal);
    sky(s, t, { low: pal.b, high: pal.hot });
    // The year alone, in the middle: its letters are 7 cells of 5 high
    chunky(s, String(year), 160, Math.round((s.h - 35) / 2), 5, { face: pal.hot, side: pal.b, edge: [255, 255, 255], depth: 3, align: "center" });
  },
};

// --- The year: the streamer, the year in chunky letters, the four figures beside the ribbons --------------------

const hero = {
  duration: 7,
  draw(s, card, t, { labels, covers, year, ribbons }) {
    const pal = PALETTES.ember;
    const dy = middle(s);
    backdrop(s, pal);
    ribbons.paint(s, 196, 14, 114, 60 + dy, t, ribbonColors(pal));

    brand(s, 10, 10, 4.8, " Wrapped");
    // Beside their picture when Twitch gave one; a long name shrinks to stay clear of the ribbons
    const left = card.cover_url ? 71 : 10;
    const width = 194 - left;
    if (card.cover_url) sharpen(s, covers, card.cover_url, 10, 27, 52, t - 0.2, pal);
    const name = { weight: 700, lines: 1, color: pal.hot };
    const size = Math.max(12, Math.min(18, (width / s.front.measure(card.streamer, { ...name, size: 100 })) * 100));
    // The two lines on the middle of the picture
    const top = 53 - (9 + size) / 2;
    s.front.type(labels.tagline, left, top, small(pal, { max: width }));
    s.front.block(card.streamer, left, top + 8, width + 1, { ...name, size, shown: chars(t, 0.2, 24) });
    // On the middle of the figures
    if (t >= 0.5) chunky(s, String(year), 10, 97 + 2 * dy, 6, { face: pal.hot, side: pal.b, edge: [255, 255, 255], depth: 4 });

    const rise = stepped(span(t, 1, 2.6), 14);
    card.figures.forEach(({ value, label }, index) => {
      const x = 188 + (index % 2) * 72;
      const y = 86 + 2 * dy + Math.floor(index / 2) * 40;
      const scale = String(value).length > 3 ? 2 : 3;
      chunky(s, String(Math.round(value * rise)), x, y, scale, { face: index % 3 ? pal.b : pal.hot, side: pal.dim, depth: 2 });
      s.front.type(label, x, y + 24, { size: 4.6, weight: 700, color: pal.hot, max: 56 });
    });
  },
};

// --- One month: its calendar with each cover on the day it was listened to, and the favourite of the chat -------

// The initials of the weekdays, Monday first, in the language of the page (5 January 2026 is a Monday)
const weekdays = (locale) => {
  const format = new Intl.DateTimeFormat(locale || "en", { weekday: "narrow" });
  return [0, 1, 2, 3, 4, 5, 6].map((day) => format.format(new Date(2026, 0, 5 + day)));
};

const month = {
  duration: 7,
  draw(s, card, t, { labels, covers, locale, clickable }) {
    const fallback = MONTHS[card.slot % MONTHS.length];
    const best = card.best;
    const pal = best ? tinted(covers, best.cover_url, fallback) : fallback;
    const dy = middle(s);
    backdrop(s, pal);
    s.back.glow(45, 85 + dy, 110, [pal.a, pal.dim], { alpha: 0.6 });

    s.front.type(card.name.slice(0, chars(t, 0.1, 30)), 10, 12, { size: 15, weight: 700, color: pal.hot, max: 100 });
    s.front.type(card.albums, 10, 31, small(pal, { max: 100 }));

    // The favourite, on the left
    if (best && t >= 0.4) {
      s.front.type(labels.favourite, 10, 43 + dy, small(pal, { alpha: 1 }));
      sharpen(s, covers, best.cover_url, 10, 49 + dy, 66, t - 0.5, pal);
      clickable(best.play, 10, 49 + dy, 66);
      s.front.block(best.name, 10, 119 + dy, 100, { size: 6.6, weight: 700, lines: 1, color: pal.hot, shown: chars(t, 1) });
      if (best.artist) s.front.type(best.artist, 10, 128 + dy, small(pal, { max: 100 }));
    }

    // The calendar, on the right: the biggest square days the rows of the month leave room for
    const gap = 2;
    const rows = Math.ceil((card.offset + card.length) / 7);
    const size = Math.min(25, Math.floor((s.h - 40 - gap * (rows - 1)) / rows));
    const left = 310 - (7 * size + 6 * gap);
    const top = 21 + Math.max(0, Math.round((s.h - 40 - (rows * (size + gap) - gap)) / 2));
    const at = (day) => {
      const index = card.offset + day - 1;
      return [left + (index % 7) * (size + gap), top + Math.floor(index / 7) * (size + gap)];
    };

    weekdays(locale).forEach((initial, i) => s.front.type(initial, left + i * (size + gap) + size / 2, top - 8, small(pal, { align: "center", alpha: 0.5 })));

    const listened = new Set(card.sessions.map((session) => session.day));
    for (let day = 1; day <= card.length; day++) {
      const [x, y] = at(day);
      // Solid, so that the spectrum of the music passes behind the calendar
      s.rect(x, y, size, size, pal.bg);
      if (listened.has(day)) continue;
      s.dither(x, y, size, size, null, pal.dim, 0.25);
      s.front.type(String(day), x + 2, y + 2, { size: 4, mono: true, color: pal.hot, alpha: 0.4 });
    }

    // The days fill up in the order of the month; several albums of a day share its square
    const every = Math.min(0.14, 2 / card.sessions.length);
    card.sessions.forEach((session, index) => {
      const same = card.sessions.filter((other) => other.day === session.day);
      const rank = same.indexOf(session);
      const [x, y] = at(session.day);
      // Alone, the whole square; two on its diagonal; more in a grid of two or three columns
      const columns = Math.ceil(Math.sqrt(Math.max(same.length, 1)));
      const part = Math.floor((size - columns + 1) / columns);
      const cell = same.length === 2 ? rank * 3 : rank;
      const px = x + (cell % columns) * (part + 1);
      const py = y + Math.floor(cell / columns) * (part + 1);
      const since = t - 0.6 - index * every;

      sharpen(s, covers, session.cover_url, px, py, part, since, pal);
      clickable(session.play, px, py, part);
    });

    // A frame around the day of the favourite
    if (best && t >= 1.6) {
      const [x, y] = at(best.day);
      s.rect(x - 1, y - 1, size + 2, 1, pal.hot);
      s.rect(x - 1, y + size, size + 2, 1, pal.hot);
      s.rect(x - 1, y - 1, 1, size + 2, pal.hot);
      s.rect(x + size, y - 1, 1, size + 2, pal.hot);
    }
  },
};

// --- The three sessions the chat came to most, on a podium: no figure, only the order ------------------------

const attendance = {
  duration: 7,
  draw(s, card, t, { labels, covers, clickable }) {
    const pal = PALETTES.sea;
    backdrop(s, pal);
    s.back.glow(160, 130 + middle(s), 150, [pal.a, pal.dim], { alpha: 0.6 });
    heading(s, labels.attendance, pal, t);

    // The first in the middle, higher; the second on the left, the third on the right
    const places = [
      { center: 160, size: 92 },
      { center: 56, size: 68 },
      { center: 264, size: 68 },
    ];
    const ground = 120 + middle(s);

    card.sessions.forEach((session, rank) => {
      const { center, size } = places[rank];
      const x = Math.round(center - size / 2);
      const y = ground - size;
      const since = t - 0.6 - (2 - rank) * 0.5;

      sharpen(s, covers, session.cover_url, x, y, size, since, pal);
      clickable(session.play, x, y, size);
      s.rect(x, y + size - 11, 11, 11, pal.hot);
      s.front.type(String(rank + 1), x + 5.5, y + size - 9.2, { size: 7, weight: 700, color: pal.bg, align: "center" });
      if (since < 0.8) return;

      // Narrower than the gap between two places: a long title takes a second line instead of its neighbour's room
      const width = 98;
      const below = s.front.block(session.name, center, ground + 5, width, { size: rank ? 6 : 7, weight: 700, color: pal.hot, align: "center", lines: 2 });
      if (session.artist) s.front.type(session.artist, center, below + 2, small(pal, { align: "center", max: width }));
      s.front.type(session.date, center, below + 9, small(pal, { align: "center", alpha: 0.5 }));
    });
  },
};

// --- The chat's best runs: three consecutive tracks of an album, one column each -------------------------------

const runs = {
  duration: 9,
  draw(s, card, t, { labels, covers, clickable }) {
    const pal = PALETTES.plum;
    const dy = middle(s);
    backdrop(s, pal);
    heading(s, labels.runs, pal, t);

    // Three columns, centred whatever their number
    const left = Math.round((320 - (card.runs.length * 102 - 6)) / 2);
    card.runs.forEach((run, index) => {
      const x = left + index * 102;
      const top = 32 + dy;
      const since = t - 0.5 - index * 0.7;
      if (index > 0) for (let y = 30 + dy; y < 150 + dy; y += 2) s.px(x - 3, y, pal.dim);
      if (since < 0) return;

      sharpen(s, covers, run.cover_url, x, top, 36, since, pal);
      clickable(run.play, x, top, 36);
      const below = s.front.block(run.name, x + 42, top, 54, { size: 6, weight: 700, lines: 2, color: pal.hot, shown: chars(since, 0.4) });
      if (run.artist) s.front.type(run.artist, x + 42, below + 2, small(pal, { max: 54 }));

      // The tracks one after the other, as they were played
      run.tracks.forEach((track, i) => {
        const at = since - 1 - i * 0.4;
        if (at < 0) return;
        const y = top + 44 + i * 12;
        clickable(track.play, x, y - 2.5, 96, 11);
        s.front.rect(x, y - 3, 96, 0.3, pal.hot, 0.25);
        s.front.type(String(track.number).padStart(2, "0"), x, y + 1, { size: 4.2, mono: true, weight: 700, color: pal.b });
        s.front.type(track.name, x + 11, y, { size: 5.4, weight: 700, color: pal.hot, max: 64 });
        s.front.type(score(track.score), x + 96, y + 1, { size: 4.2, mono: true, weight: 700, color: pal.hot, align: "right" });
      });

      if (since >= 2.6) {
        const rise = stepped(span(since, 2.6, 3.4), 10);
        chunky(s, score(run.average * rise), x, top + 86, 3, { face: pal.hot, side: pal.b, edge: [255, 255, 255], depth: 2 });
      }
    });
  },
};

// --- The album or the single of the year: big, in its own colours, with the chat's score and the streamer's ------

const best = (title, record) => ({
  duration: 7,
  draw(s, card, t, { labels, covers, streamer, clickable, step, since }) {
    const session = card.session;
    const pal = tinted(covers, session.cover_url, PALETTES.ember);
    const dy = middle(s);
    backdrop(s, pal);
    s.back.glow(65, 90 + dy, 110, [pal.a, pal.dim], { alpha: 0.75 });

    // Kept secret until the click: the cover in a few large blocks, and no name
    if (card.hidden && step === 0) {
      cover(s, covers, session.cover_url, 10, 35 + dy, 110, { res: 6, pal });
      s.front.type(labels[title], 132, 24 + dy, small(pal, { alpha: 1 }));
      chunky(s, "?", 205, 62 + dy, 9, { face: pal.hot, side: pal.b, edge: [255, 255, 255], depth: 3, align: "center" });
      return;
    }
    // Its timings start at the click that uncovers it
    const at = card.hidden ? since : t;

    if (record) {
      disc(s, covers, session.cover_url, 65, 90 + dy, 55, at < 0.3 ? 0 : turn(at), { pal, hole: 2 });
      clickable(session.play, 10, 35 + dy, 110);
    } else {
      sharpen(s, covers, session.cover_url, 10, 35 + dy, 110, at - 0.3, pal);
      clickable(session.play, 10, 35 + dy, 110);
    }

    // The column right of the cover: the title on top, then the two scores side by side
    const x = 132;
    const width = 178;
    s.front.type(labels[title], x, 24 + dy, small(pal, { alpha: 1 }));
    if (at < 1) return;
    const y = s.front.block(session.name, x, 32 + dy, width, { size: 13, weight: 700, lines: 2, leading: 1, color: pal.hot, shown: chars(at, 1) });
    // A single plays from its title too
    if (record) clickable(session.play, x, 32 + dy, width, y - 32 - dy);
    if (session.artist) s.front.type(session.artist, x, y + 3, { size: 5.2, mono: true, upper: true, spacing: 0.2, color: pal.hot, alpha: 0.8, max: width });

    // The two scores one above the other, each under its legend: the chat's on the left, the streamer's on the
    // right. The chat's in the light of the cover, the streamer's in its most vivid colour.
    const scale = 5;
    const scores = [
      { value: session.score, label: labels.chat, from: 2.2, face: pal.hot, side: pal.b, top: 66 },
      { value: session.streamer, label: streamer || "", from: 2.8, face: pal.b, side: pal.dim, top: 112 },
    ];
    scores.forEach(({ value, label, from, face, side, top }, index) => {
      if (value == null || at < from) return;
      const text = score(value * stepped(span(at, from, from + 1), 10));
      // The streamer's ends at the right of the column, laid out from its final width so it does not move as it counts up
      const left = index === 0 ? x : x + width - (score(value).length * 6 - 1) * scale;
      s.front.type(label, left, top + dy, small(pal, { alpha: 0.85, max: x + width - left }));
      chunky(s, text, left, top + 7 + dy, scale, { face, side, edge: [255, 255, 255], depth: 3 });
    });
  },
});

// --- The ten best albums or singles, in two columns ------------------------------------------------------------

const top = (title, record) => ({
  duration: 4,
  draw(s, card, t, { labels, covers, clickable, step, since: stepped }) {
    const pal = record ? PALETTES.mint : PALETTES.ember;
    backdrop(s, pal);
    heading(s, labels[title], pal, t);

    const count = card.sessions.length;
    card.sessions.forEach((session, index) => {
      const x = 10 + Math.floor(index / 5) * 155;
      const y = 30 + middle(s) + (index % 5) * 26;
      // One place more at each click, from the last; the first is for the next card
      const shown = index > 0 && index >= count - 1 - step;
      const since = index === count - 1 - step ? stepped : SETTLED;

      s.front.type(String(index + 1).padStart(2, "0"), x, y + 6, { size: 5, mono: true, weight: 700, color: pal.hot, alpha: 0.6 });
      if (index % 5) s.front.rect(x + 40, y - 2.5, 105, 0.3, pal.hot, 0.25);
      if (!shown) {
        s.dither(x + 13, y, 22, 22, null, pal.dim, 0.5);
        s.front.type("?", x + 40, y + 6, { size: 9, weight: 700, color: pal.hot, alpha: 0.35 });
        return;
      }

      if (record) {
        disc(s, covers, session.cover_url, x + 24, y + 11, 11, turn(t) + index, { pal, hole: 1 });
        clickable(session.play, x + 13, y, 132, 22);
      } else {
        sharpen(s, covers, session.cover_url, x + 13, y, 22, since, pal);
        clickable(session.play, x + 13, y, 22);
      }

      s.front.block(session.name, x + 40, y + 3, 82, { size: 6.2, weight: 700, lines: 1, color: pal.hot, shown: chars(since, 0.1) });
      if (session.artist) s.front.type(session.artist, x + 40, y + 11.5, small(pal, { max: 82 }));
      s.front.type(score(session.score), x + 145, y + 5, { size: 9, weight: 700, color: pal.b, align: "right" });
    });
  },
});

// --- The chat and the streamer: the album they agreed on most, and the one they agreed on least ----------------

const versus = {
  duration: 9,
  draw(s, card, t, { labels, covers, streamer, clickable }) {
    const pal = PALETTES.sea;
    const dy = middle(s);
    backdrop(s, pal);
    s.front.type(card.title.slice(0, chars(t, 0.1, 40)), 10, 12, { size: 10, weight: 700, color: pal.hot, max: 300 });

    const sides = [
      [labels.together, card.together],
      [labels.apart, card.apart[0]],
    ].filter(([, session]) => session);

    sides.forEach(([label, session], index) => {
      // Two halves of the card, or its middle when there is only one album
      const center = sides.length === 1 ? 160 : 85 + index * 150;
      const since = t - 0.5 - index * 1.2;
      if (since < 0) return;

      s.front.type(label, center, 29 + dy, { size: 7.5, weight: 700, color: pal.b, align: "center", max: 140 });
      sharpen(s, covers, session.cover_url, center - 33, 40 + dy, 66, since, pal);
      clickable(session.play, center - 33, 40 + dy, 66);
      s.front.block(session.name, center, 111 + dy, 140, { size: 7, weight: 700, lines: 1, color: pal.hot, align: "center", shown: chars(since, 0.2) });
      if (session.artist) s.front.type(session.artist, center, 120.5 + dy, small(pal, { align: "center", max: 140 }));
      if (since < 1) return;

      [
        [labels.chat, session.score, pal.hot, -37],
        [streamer, session.streamer, pal.b, 37],
      ].forEach(([who, value, face, offset]) => {
        s.front.type(who, center + offset, 130 + dy, small(pal, { align: "center", max: 54 }));
        chunky(s, score(value), center + offset, 136 + dy, 3, { face, side: pal.dim, depth: 2, align: "center" });
      });
    });
    if (sides.length === 2) for (let y = 30 + dy; y < 155 + dy; y += 2) s.px(160, y, pal.dim);
  },
};

// --- The track of the year: the one the chat rated best, playing as it comes up --------------------------------

const track = {
  duration: 9,
  draw(s, card, t, { labels, covers, clickable }) {
    const session = card.session;
    const pal = tinted(covers, session.cover_url, PALETTES.plum);
    const dy = middle(s);
    backdrop(s, pal);
    s.back.glow(65, 90 + dy, 110, [pal.a, pal.dim], { alpha: 0.75 });
    sharpen(s, covers, session.cover_url, 10, 35 + dy, 110, t - 0.3, pal);
    clickable(card.play, 10, 35 + dy, 110);

    s.front.type(labels.track_of_year, 132, 35 + dy, small(pal, { alpha: 1 }));
    const y = s.front.block(card.name, 132, 44 + dy, 178, { size: 14, weight: 700, lines: 2, leading: 1, color: pal.hot, shown: chars(t, 0.8) });
    const from = [session.artist, session.name].filter(Boolean).join(" · ");
    s.front.type(from, 132, y + 4, { size: 5.2, mono: true, upper: true, spacing: 0.2, color: pal.hot, alpha: 0.8, max: 178 });
    if (t < 1.6) return;
    s.front.type(labels.chat, 132, 102 + dy, small(pal, { alpha: 0.85 }));
    chunky(s, score(card.score * stepped(span(t, 1.6, 2.6), 10)), 132, 109 + dy, 6, { face: pal.hot, side: pal.b, edge: [255, 255, 255], depth: 3 });
  },
};

// --- Every cover of the year, in order ---------------------------------------

const wall = {
  duration: 10,
  draw(s, card, t, { labels, covers, clickable }) {
    const pal = PALETTES.plum;
    const n = card.covers.length;
    const area = { w: 300, h: s.h - 48 };

    // The biggest cells that fit every cover
    let cell = 40;
    while (cell > 4 && Math.ceil(n / Math.floor((area.w + 1) / (cell + 1))) * (cell + 1) - 1 > area.h) cell--;
    const per = Math.floor((area.w + 1) / (cell + 1));
    const rows = Math.ceil(n / per);
    const left = Math.round((s.w - (Math.min(n, per) * (cell + 1) - 1)) / 2);
    const top = 28 + Math.round((area.h - (rows * (cell + 1) - 1)) / 2);
    const every = Math.min(0.05, 4 / Math.max(1, n));

    backdrop(s, pal);
    heading(s, labels.covers, pal, t);
    card.covers.forEach(({ cover_url, play }, index) => {
      const x = left + (index % per) * (cell + 1);
      const y = top + Math.floor(index / per) * (cell + 1);
      const since = t - 0.4 - index * every;
      if (since < 0) return s.dither(x, y, cell, cell, null, pal.dim, 0.4);
      sharpen(s, covers, cover_url, x, y, cell, since, pal);
      clickable(play, x, y, cell);
    });
  },
};

// --- The end: from "see you next year" to the Wrapped of the chat, moved by the song ----------------------------
//
// `t` is where the song is, in seconds. Measured on `end_song.mp3` (124 beats a minute): the bass comes in, the chords
// open, they change four times, the voice sings eight phrases, two hits, the drop.

const BEAT = 60 / 124;
// One of its beats: the same grid holds for the whole song
const ON_BEAT = 54.39;
const BASS = 4.08;
const CHORDS = 7.95;
// The last sung phrase: from there to the hits, only the announce of what comes
export const ANNOUNCE = 49.28;
const VOICE = 23.43;
const HITS = [53.42, 53.78];
const DROP = 54.33;
// The chorus lasts sixteen bars from the drop
const CHORUS_END = ON_BEAT + 64 * BEAT;
// 1 on each beat, gone before the next
const pulse = (t) => Math.exp(-7 * ((((t - ON_BEAT) % BEAT) + BEAT) % BEAT));

// How a text comes in, from its age in seconds
const settle = (age, length) => 1 - (1 - Math.min(1, age / length)) ** 3;
const MOVES = {
  slam: (age) => ({ scale: 1 + 0.9 * (1 - settle(age, 0.2)), alpha: Math.min(1, age / 0.06) }),
  zoom: (age) => ({ scale: 0.15 + 0.85 * settle(age, 0.3) }),
  left: (age) => ({ dx: -360 * (1 - settle(age, 0.3)) }),
  right: (age) => ({ dx: 360 * (1 - settle(age, 0.3)) }),
  rise: (age) => ({ dy: 200 * (1 - settle(age, 0.3)) }),
  shake: (age) => ({ dx: 9 * Math.exp(-7 * age) * Math.sin(70 * age), dy: 6 * Math.exp(-7 * age) * Math.cos(57 * age) }),
  swing: (age) => ({ turn: -0.35 * Math.exp(-5 * age) * Math.cos(16 * age) }),
};

// Each text of the card (`lines`), when it comes in and how
const LINES = [
  [10.6, "hours", "slam", "plum"],
  [13.5, "sessions", "left", "ember"],
  [15.68, "collections", "right", "sea"],
  [18.34, "albums", "left", "mint"],
  [21.24, "artists", "right", "ember"],
  [VOICE, "numbers", "slam", "plum"],
  [26.58, "support", "zoom", "sea"],
  [30.43, "buy", "shake", "mint"],
  [34.07, "concerts", "swing", "ember"],
];
// "Thank you" for the year that ends, its reels, then "See you" in the next one
const THANKS = 38.77;
const SPINS = 41.82;
const NEXT_YEAR = 46.09;
// The reels of a whole line stop half a beat after each other
const APART = BEAT / 2;

const lineAt = (t) => (t < THANKS ? LINES.findLast(([at]) => t >= at) : null);

// What the closing card says at `t`
function says(s, card, t, labels) {
  const y = Math.round(s.h / 2);
  // Only the stars, until the bass
  if (t < BASS) return;

  if (t < LINES[0][0]) {
    // The year in one ink, what is said of it in another
    const inks = card.lines.year.split(/\s+/).map((word) => (/\d/.test(word) ? 2 : 0));
    const timing = { start: BASS, stop: CHORDS, apart: APART, inks };
    return reels(s, card.lines.year, y, t, timing, { scale: settle(t - BASS, 0.3) });
  }

  const line = lineAt(t);
  if (line) {
    const [at, text, move] = line;
    const { dx = 0, dy = 0, scale = 1, turn = 0, alpha = 1 } = MOVES[move](t - at);
    // A light swell on each beat, but where the voice comes in
    const beat = at === VOICE ? 0 : pulse(t);
    return shout(s, card.lines[text], { x: 160 + dx, y: y + dy, scale: scale * (1 + 0.03 * beat), turn, alpha, ink: LINES.indexOf(line) });
  }

  if (t < ANNOUNCE) {
    return reels(s, card.words, y, t, { start: SPINS, stop: NEXT_YEAR, apart: APART, before: card.thanks }, MOVES.rise(t - THANKS));
  }
  if (t < HITS[0]) return typed(s, card.teaser, y, t - ANNOUNCE, 0.04);

  // One word for each hit, the last one with the drop, then all on the beat until the chorus ends
  const beat = t >= ON_BEAT && t < CHORUS_END ? pulse(t) : 0;
  stacked(s, labels.yours, 10, 158, (i, count) => {
    const at = i === count - 1 ? DROP : HITS[i];
    return t < at ? 0 : 1 + 0.9 * (1 - settle(t - at, 0.16)) + 0.05 * beat;
  });
}

// The moments that show, together, everything it says: the reels all along, the rest once it is there
const during = (from, to) => Array.from({ length: Math.ceil((to - from) * 30) }, (_, i) => from + i / 30);
const REHEARSED = [...during(BASS, CHORDS + 0.1), ...LINES.map(([at]) => at), THANKS, ...during(SPINS, NEXT_YEAR + 0.1), HITS[0] - 0.01, DROP];

const addressOf = (s, card, y) => address(s, card.address, 244, y, { size: 14, max: 132, color: PALETTES.plum.hot });

const finale = {
  duration: 60,
  draw(s, card, t, { labels, link }) {
    const pal = PALETTES[lineAt(t)?.[3] || "plum"];
    backdrop(s, pal);
    sky(s, t, { low: pal.b, high: pal.hot });
    says(s, card, t, labels);
    if (t < DROP) return;

    const { top, side } = qr(s, card.url, 244, Math.round(s.h / 2) - 7, pal);
    const { width, height } = addressOf(s, card, top + side + 5);
    link(card.url, 244 - width / 2, top + side + 5, width, height);
  },
  // Its type, printed before the card comes
  rehearse: (s, card, { labels }) =>
    rehearse(
      s,
      (stage, t) => {
        says(stage, card, t, labels);
        if (t >= DROP) addressOf(stage, card, 0);
      },
      REHEARSED,
    ),
};

const scenes = {
  versus,
  track,
  finale,
  waiting,
  hero,
  month,
  attendance,
  runs,
  album: best("album_of_year", false),
  albums: top("albums", false),
  single: best("single_of_year", true),
  singles: top("singles", true),
  wall,
};

// A card this page does not know: an empty card, passed quickly
const unknown = { duration: 2, draw: (s) => backdrop(s, PALETTES.plum) };

export const scene = (card) => scenes[card?.type] || unknown;
