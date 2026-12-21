import { PALETTES, backdrop, brand, chars, chunky, clamp, cover, coverPalette, disc, score, skyline, span, stepped } from "../kit";

// The cards of the Wrapped of a streamer: wide posters as big as the window, drawn in a frame 320 pixels of the
// grid wide and at least 170 high, centred in a wider window. Headings hold the top, the foot the bottom, and the body of a card is laid out for 180 rows
// then moved by `middle` to the middle of the height the window gives. Each scene draws one
// frame from the seconds since its card came up: `draw(screen, card, seconds, context)`, and says how long it
// lasts with `duration`. The hook writes the foot of every card, 10 pixels from the bottom.

export const COLS = 320;
export const ROWS = 170;

// How far the body of a card moves down from where it sits on a card 180 rows high. Never up: on a shorter
// card it would run into the headings (the counts of the months over their covers).
const middle = (s) => Math.max(0, Math.round((s.h - 180) / 2));

const QUARTERS = [PALETTES.mint, PALETTES.sea, PALETTES.ember, PALETTES.plum];

const small = (pal, extra = {}) => ({ size: 3.8, mono: true, upper: true, spacing: 0.2, color: pal.hot, alpha: 0.72, ...extra });
const heading = (s, text, pal, t) => s.front.type(text.slice(0, chars(t, 0.1, 40)), 10, 12, { size: 10, weight: 700, color: pal.hot });
// A record turns in small jumps, like the records of the viewer Wrapped
const turn = (t) => Math.floor(t * 10) * 0.35;

// A cover sharpening from one block to its full mosaic, `since` seconds after it starts
function sharpen(s, covers, url, x, y, size, since, pal) {
  if (since < 0) return s.dither(x, y, size, size, null, pal.dim, 0.5);
  const res = [1, 2, 4, 8, 16, 64][Math.min(5, Math.floor(since / 0.12))];
  cover(s, covers, url, x, y, size, { res, pal });
}

// The colours of a cover: its average for the ground, its most vivid part for the light. The fallback until it loads.
function tinted(covers, url, fallback) {
  const level = covers.level(url, 4);
  if (!level) return fallback;

  const cells = [];
  for (let i = 0; i < level.data.length; i += 4) cells.push([level.data[i], level.data[i + 1], level.data[i + 2]]);
  const vivid = (c) => (Math.max(...c) - Math.min(...c)) * (0.4 + Math.max(...c) / 255);
  const average = [0, 1, 2].map((k) => cells.reduce((sum, c) => sum + c[k], 0) / cells.length);
  const hex = (c) => `#${c.map((v) => Math.round(v).toString(16).padStart(2, "0")).join("")}`;

  return coverPalette([hex(average), hex(cells.reduce((best, c) => (vivid(c) > vivid(best) ? c : best)))], fallback);
}

// --- The year: the streamer, the year in chunky letters, the four figures over a skyline ------------------

const hero = {
  duration: 6,
  draw(s, card, t, { labels, year }) {
    const pal = PALETTES.plum;
    backdrop(s, pal);
    s.back.glow(80, 140, 150, [pal.a, pal.dim], { alpha: 0.8 });

    brand(s, 10, 10, 4.8, " Wrapped");
    s.front.type(labels.tagline, 10, 32, small(pal));
    s.front.block(card.streamer, 10, 39, 176, { size: 16, weight: 700, lines: 1, color: pal.hot, shown: chars(t, 0.2, 24) });
    if (t >= 0.5) chunky(s, String(year), 10, s.h - 71, 7, { face: pal.hot, side: pal.b, edge: [255, 255, 255], depth: 4 });

    const dy = middle(s);
    skyline(s, 196, 14, 114, 60 + dy, t, 0.55, pal, 3);

    const rise = stepped(span(t, 1, 2.6), 14);
    card.figures.forEach(({ value, label }, index) => {
      const x = 196 + (index % 2) * 60;
      const y = 86 + 2 * dy + Math.floor(index / 2) * 40;
      const scale = String(value).length > 3 ? 2 : 3;
      chunky(s, String(Math.round(value * rise)), x, y, scale, { face: index % 3 ? pal.b : pal.hot, side: pal.dim, depth: 2 });
      s.front.type(label, x, y + 24, { size: 4.6, weight: 700, color: pal.hot, max: 56 });
    });
  },
};

// --- Three months: each one its covers as a mosaic, and the album the chat liked best ----------------------

const quarter = {
  duration: 8,
  draw(s, card, t, { labels, covers }) {
    const pal = QUARTERS[card.slot % QUARTERS.length];
    const dy = middle(s);
    backdrop(s, pal);

    card.months.forEach((month, index) => {
      const x = 10 + index * 102;
      const since = t - index * 0.5;
      if (index > 0) for (let y = 12; y < s.h - 18; y += 2) s.px(x - 3, y, pal.dim);

      s.front.type(month.name, x, 12, { size: 10, weight: 700, color: pal.hot, max: 64 });
      if (since >= 0.3)
        chunky(s, String(month.count), x + 96, 12, 2, { face: month.count ? pal.hot : pal.dim, side: month.count ? pal.b : pal.bg, depth: 2, align: "right" });

      const top = 32 + dy;
      const room = 76;
      if (month.count === 0) {
        s.dither(x, top, 96, room, null, pal.dim, 0.35);
        s.front.type(labels.no_session, x + 48, top + room / 2 - 2, small(pal, { align: "center" }));
        return;
      }

      // As many columns as make the covers the biggest, in the room the month has
      const gap = 2;
      const urls = month.covers;
      const fit = (columns) => {
        const rows = Math.ceil(urls.length / columns);
        return Math.min(Math.floor((96 - gap * (columns - 1)) / columns), Math.floor((room - gap * (rows - 1)) / rows));
      };
      const columns = [1, 2, 3, 4].reduce((best, columns) => (fit(columns) > fit(best) ? columns : best), 1);
      const size = fit(columns);
      const left = Math.round(x + 48 - (columns * size + gap * (columns - 1)) / 2);
      urls.forEach((url, i) => {
        sharpen(s, covers, url, left + (i % columns) * (size + gap), top + Math.floor(i / columns) * (size + gap), size, since - 0.4 - i * (0.72 / urls.length), pal);
      });

      const best = month.best;
      if (!best || since < 1.6) return;
      s.front.type(labels.favourite, x, 116 + dy, small(pal));
      s.front.block(best.name, x, 122 + dy, 96, { size: 6.4, weight: 700, lines: 1, color: pal.hot, shown: chars(since, 1.6) });
      if (best.artist) s.front.type(best.artist, x, 130.5 + dy, small(pal, { max: 96 }));
      if (since >= 2) chunky(s, score(best.score), x, 140 + dy, 2, { face: pal.hot, side: pal.dim, depth: 2 });
    });
  },
};

// --- The three sessions the chat came to most, on a podium: no figure, only the order ------------------------

const attendance = {
  duration: 7,
  draw(s, card, t, { labels, covers }) {
    const pal = PALETTES.sea;
    backdrop(s, pal);
    s.back.glow(160, 130 + middle(s), 150, [pal.a, pal.dim], { alpha: 0.6 });
    heading(s, labels.attendance, pal, t);

    // The first in the middle, higher; the second on the left, the third on the right
    const places = [
      { center: 160, size: 92 },
      { center: 66, size: 68 },
      { center: 254, size: 68 },
    ];
    const ground = 120 + middle(s);

    card.sessions.forEach((session, rank) => {
      const { center, size } = places[rank];
      const x = Math.round(center - size / 2);
      const y = ground - size;
      const since = t - 0.6 - (2 - rank) * 0.5;

      sharpen(s, covers, session.cover_url, x, y, size, since, pal);
      s.rect(x, y + size - 11, 11, 11, pal.hot);
      s.front.type(String(rank + 1), x + 5.5, y + size - 9.2, { size: 7, weight: 700, color: pal.bg, align: "center" });
      if (since < 0.8) return;

      const width = size + 24;
      s.front.type(session.name, center, ground + 5, { size: rank ? 6 : 7, weight: 700, color: pal.hot, align: "center", max: width });
      if (session.artist) s.front.type(session.artist, center, ground + 14, small(pal, { align: "center", max: width }));
      s.front.type(session.date, center, ground + 21, small(pal, { align: "center", alpha: 0.5 }));
    });
  },
};

// --- The chat's best runs: three consecutive tracks of an album, one column each -------------------------------

const runs = {
  duration: 9,
  draw(s, card, t, { labels, covers }) {
    const pal = PALETTES.plum;
    const dy = middle(s);
    backdrop(s, pal);
    heading(s, labels.runs, pal, t);

    // Columns of the same width as the months, centred whatever their number
    const left = Math.round((320 - (card.runs.length * 102 - 6)) / 2);
    card.runs.forEach((run, index) => {
      const x = left + index * 102;
      const top = 32 + dy;
      const since = t - 0.5 - index * 0.7;
      if (index > 0) for (let y = 30 + dy; y < 150 + dy; y += 2) s.px(x - 3, y, pal.dim);
      if (since < 0) return;

      sharpen(s, covers, run.cover_url, x, top, 36, since, pal);
      const below = s.front.block(run.name, x + 42, top, 54, { size: 6, weight: 700, lines: 2, color: pal.hot, shown: chars(since, 0.4) });
      if (run.artist) s.front.type(run.artist, x + 42, below + 2, small(pal, { max: 54 }));

      // The tracks one after the other, as they were played
      run.tracks.forEach((track, i) => {
        const at = since - 1 - i * 0.4;
        if (at < 0) return;
        const y = top + 44 + i * 12;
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
  draw(s, card, t, { labels, covers, streamer }) {
    const session = card.session;
    const pal = tinted(covers, session.cover_url, PALETTES.ember);
    const dy = middle(s);
    backdrop(s, pal);
    s.back.glow(65, 90 + dy, 110, [pal.a, pal.dim], { alpha: 0.75 });

    if (record) disc(s, covers, session.cover_url, 65, 90 + dy, 55, t < 0.3 ? 0 : turn(t), { pal, hole: 2 });
    else sharpen(s, covers, session.cover_url, 10, 35 + dy, 110, t - 0.3, pal);

    // The column right of the cover: the title on top, then the two scores side by side
    const x = 132;
    const width = 178;
    s.front.type(labels[title], x, 24 + dy, small(pal, { alpha: 1 }));
    if (t < 1) return;
    const y = s.front.block(session.name, x, 32 + dy, width, { size: 13, weight: 700, lines: 2, leading: 1, color: pal.hot, shown: chars(t, 1) });
    if (session.artist) s.front.type(session.artist, x, y + 3, { size: 5.2, mono: true, upper: true, spacing: 0.2, color: pal.hot, alpha: 0.8, max: width });

    // The two scores one above the other, each under its legend: the chat's on the left, the streamer's on the
    // right. The chat's in the light of the cover, the streamer's in its most vivid colour.
    const scale = 5;
    const scores = [
      { value: session.score, label: labels.chat, from: 2.2, face: pal.hot, side: pal.b, top: 66 },
      { value: session.streamer, label: streamer || "", from: 2.8, face: pal.b, side: pal.dim, top: 112 },
    ];
    scores.forEach(({ value, label, from, face, side, top }, index) => {
      if (value == null || t < from) return;
      const text = score(value * stepped(span(t, from, from + 1), 10));
      // The streamer's ends at the right of the column, laid out from its final width so it does not move as it counts up
      const left = index === 0 ? x : x + width - (score(value).length * 6 - 1) * scale;
      s.front.type(label, left, top + dy, small(pal, { alpha: 0.85, max: x + width - left }));
      chunky(s, text, left, top + 7 + dy, scale, { face, side, edge: [255, 255, 255], depth: 3 });
    });
  },
});

// --- The ten best albums or singles, in two columns ------------------------------------------------------------

const top = (title, record) => ({
  duration: 9,
  draw(s, card, t, { labels, covers }) {
    const pal = record ? PALETTES.mint : PALETTES.ember;
    backdrop(s, pal);
    heading(s, labels[title], pal, t);

    card.sessions.forEach((session, index) => {
      const x = 10 + Math.floor(index / 5) * 155;
      const y = 30 + middle(s) + (index % 5) * 26;
      const since = t - 0.4 - index * 0.25;
      if (since < 0) return;

      s.front.type(String(index + 1).padStart(2, "0"), x, y + 6, { size: 5, mono: true, weight: 700, color: pal.hot, alpha: 0.6 });
      if (record) disc(s, covers, session.cover_url, x + 24, y + 11, 11, turn(t) + index, { pal, hole: 1 });
      else sharpen(s, covers, session.cover_url, x + 13, y, 22, since, pal);

      s.front.block(session.name, x + 40, y + 3, 82, { size: 6.2, weight: 700, lines: 1, color: pal.hot, shown: chars(since, 0.1) });
      if (session.artist) s.front.type(session.artist, x + 40, y + 11.5, small(pal, { max: 82 }));
      s.front.type(score(session.score), x + 145, y + 5, { size: 9, weight: 700, color: index ? pal.b : pal.hot, align: "right" });
      if (index % 5) s.front.rect(x + 40, y - 2.5, 105, 0.3, pal.hot, 0.25);
    });
  },
});

// --- Every cover of the year, in order: albums square, singles as records ---------------------------------------

const wall = {
  duration: 10,
  draw(s, card, t, { labels, covers }) {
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
    card.covers.forEach(({ cover_url, single }, index) => {
      const x = left + (index % per) * (cell + 1);
      const y = top + Math.floor(index / per) * (cell + 1);
      const since = t - 0.4 - index * every;
      if (since < 0) return s.dither(x, y, cell, cell, null, pal.dim, 0.4);
      if (single) disc(s, covers, cover_url, x + cell / 2 - 0.5, y + cell / 2 - 0.5, cell / 2, 0, { pal, hole: clamp(cell / 16, 0.5, 1.5), label: 0.8 });
      else sharpen(s, covers, cover_url, x, y, cell, since, pal);
    });
  },
};

const scenes = {
  hero,
  quarter,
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
