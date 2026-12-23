import { PALETTES, backdrop, clamp, cover, disc, hash, span } from "../wrapped/renders/pixel/kit";

// One small square picture for each feature of the home page, each in its own colours. Only one thing happens in each.

// A colour of the home page only
const rgb = (color) => [1, 3, 5].map((i) => parseInt(color.slice(i, i + 2), 16));
const LIME = { bg: rgb("#090c03"), dim: rgb("#26330b"), a: rgb("#5d7a18"), b: rgb("#c8e04f"), hot: rgb("#fbffe6") };

// Only what `seen` lets through is drawn
const through = (s, seen) => {
  const view = Object.create(s);
  view.px = (x, y, color) => seen(x, y) && s.px(x, y, color);
  return view;
};

const urlOf = (urls, i) => urls[i % Math.max(1, urls.length)];

// A record that turns
function sessions(s, t, covers, urls) {
  const pal = PALETTES.ember;
  backdrop(s, pal);
  disc(s, covers, urlOf(urls, 0), Math.round(s.cols / 2), Math.round(s.h / 2), Math.floor(s.h / 2) - 2, Math.floor(t * 6) * 0.07, { pal });
}

// The three best albums of a year, that take their place on a podium: the third, the second, then the first under
// confetti. They leave together, and three others come.
const PODIUM_S = 8;
const LEAVE_S = 7;
const COVER = 15;
const STEPS = [
  { rank: 3, x: 35, height: 8, at: 0.3 },
  { rank: 2, x: 2, height: 13, at: 1 },
  { rank: 1, x: 18, height: 20, at: 1.9 },
];
const DIGITS = { 1: ["010", "110", "010", "010", "111"], 2: ["111", "001", "111", "100", "111"], 3: ["111", "001", "111", "001", "111"] };
const CONFETTI = 26;

// Goes a little too high, and comes back
const spring = (p) => 1 + 2.7 * (p - 1) ** 3 + 1.7 * (p - 1) ** 2;

function retrospectives(s, t, covers, urls) {
  const pal = PALETTES.sea;
  backdrop(s, pal);
  const at = t % PODIUM_S;
  const year = Math.floor(t / PODIUM_S);
  const foot = s.h - 5;
  // What is still under the ground is hidden
  const above = through(s, (_x, y) => y < foot);

  for (const { rank, x, height, at: from } of STEPS) {
    const up = spring(span(at, from, from + 0.6)) * (1 - span(at, LEAVE_S, LEAVE_S + 0.5) ** 2);
    const top = foot - Math.round((height + COVER) * up) + COVER;
    cover(above, covers, urlOf(urls, year * 3 + rank), x, top - COVER, COVER, { res: COVER, pal });
    if (top >= foot) continue;
    s.rect(x, top, COVER, foot - top, rank === 1 ? pal.b : pal.a);
    DIGITS[rank].forEach((row, j) =>
      [...row].forEach((dot, i) => dot === "1" && above.px(x + 6 + i, top + 2 + j, rank === 1 ? pal.bg : pal.hot)),
    );
  }

  s.rect(1, foot, s.cols - 2, 1, pal.b);
  confetti(s, at - 2.2, year, foot, [pal.hot, pal.b, PALETTES.ember.b, PALETTES.mint.hot]);
}

// Thrown from behind the winner, they fall down to the ground
function confetti(s, t, seed, foot, inks) {
  if (t < 0) return;
  for (let i = 0; i < CONFETTI; i++) {
    const x = s.cols / 2 + (hash(i, seed) - 0.5) * 60 * (1 - Math.exp(-2.5 * t));
    const y = 14 - (8 + 22 * hash(i, seed, 1)) * t + 17 * t * t;
    // One dot or two, as it spins
    const wide = Math.floor(t * 8 + i) % 2;
    if (y >= 0 && y < foot) s.rect(clamp(Math.round(x), 0, s.cols - 2), Math.round(y), 1 + wide, 1, inks[i % inks.length]);
  }
}

// Two covers, picked in turn
function collections(s, t, covers, urls) {
  const pal = PALETTES.mint;
  backdrop(s, pal);
  const size = 22;
  const top = Math.round((s.h - size) / 2);
  const picked = Math.floor(t / 1.8) % 2;
  [0, 1].forEach((side) => {
    const x = Math.round(s.cols / 2) + (side ? 2 : -2 - size);
    cover(s, covers, urlOf(urls, side + 5), x, top, size, { res: size, pal });
    s.rect(x, top + size + 2, size, 2, side === picked ? pal.hot : pal.dim);
  });
}

// The tracks played on a stream: a new one comes in at the top and pushes the others down
const TRACK_S = 2.2;
const ROW = 13;

function radio(s, t, covers, urls) {
  const pal = PALETTES.plum;
  backdrop(s, pal);
  const last = Math.floor(t / TRACK_S);
  const pushed = 1 - (1 - span(t % TRACK_S, 0, 0.35)) ** 3;
  for (let i = 0; i < 5; i++) {
    const track = last - i + 5;
    const y = Math.round((i - 1 + pushed) * ROW) + 1;
    cover(s, covers, urlOf(urls, track), 1, y, 11, { res: 11, pal });
    s.rect(15, y + 2, 16 + Math.floor(hash(track, 1) * 19), 3, i === 0 ? pal.hot : pal.b);
    s.rect(15, y + 7, 10 + Math.floor(hash(track, 2) * 14), 2, i === 0 ? pal.b : pal.a);
  }
}

// A stream, and over it the album being played with its score, that fills up as the chat votes
const VOTE_S = 4;

function overlays(s, t, covers, urls) {
  const pal = LIME;
  backdrop(s, pal);
  const [top, foot] = [5, 47];
  s.rect(1, top, s.cols - 2, foot - top, pal.b);
  s.rect(2, top + 1, s.cols - 4, foot - top - 2, pal.dim);
  // The streamer, down to the strip
  const strip = foot - 15;
  for (let y = top + 3; y < strip; y++) {
    for (let x = 12; x <= 40; x++) {
      const head = (x - 26) ** 2 + (y - 14) ** 2 < 32;
      const shoulders = y > 20 && ((x - 26) / 14) ** 2 + ((y - 33) / 12) ** 2 < 1;
      if (head || shoulders) s.px(x, y, pal.a);
    }
  }

  const album = Math.floor(t / VOTE_S);
  const score = 0.55 + 0.45 * hash(album, 4);
  s.rect(4, strip, s.cols - 8, 13, pal.bg);
  cover(s, covers, urlOf(urls, album + 2), 5, foot - 14, 11, { res: 11, pal });
  s.rect(18, foot - 12, 18, 2, pal.hot);
  s.rect(18, foot - 7, 28, 4, pal.dim);
  s.rect(18, foot - 7, Math.round(28 * score * (1 - (1 - span(t % VOTE_S, 0.3, 2.6)) ** 2)), 4, pal.b);
}

// What else than an album can be rated, in turn: a playlist, a single, a clip. Each comes in as a few large pixels
const KIND_S = 2.4;

function kinds(s, t, covers, urls) {
  const pal = PALETTES.ember;
  backdrop(s, pal);
  const kind = Math.floor(t / KIND_S) % 3;
  const since = t % KIND_S;
  const at = (size) => ({ res: since < 0.12 ? 4 : since < 0.24 ? 8 : size, pal });
  const middle = Math.round(s.h / 2);

  if (kind === 0) {
    for (let i = 0; i < 4; i++) cover(s, covers, urlOf(urls, i + 3), 5 + (i % 2) * 22, middle - 21 + (i >> 1) * 22, 20, at(20));
  } else if (kind === 1) {
    disc(s, covers, urlOf(urls, 7), 33, middle, 14, 0, { pal });
    cover(s, covers, urlOf(urls, 7), 3, middle - 15, 30, at(30));
  } else {
    const [w, h] = [46, 26];
    const wide = through(s, (_x, y) => Math.abs(y - middle + 2) < h / 2);
    cover(wide, covers, urlOf(urls, 8), 3, middle - 2 - w / 2, w, at(w));
    // Play
    s.rect(18, middle - 9, 16, 14, pal.bg);
    for (let i = 0; i < 7; i++) s.rect(23 + i, middle - 7 + Math.ceil(i * 0.7), 1, 10 - 2 * Math.ceil(i * 0.7), pal.hot);
    s.rect(3, middle + 13, w, 2, pal.dim);
    s.rect(3, middle + 13, 17, 2, pal.b);
  }
}

export const FEATURES = { sessions, retrospectives, collections, radio, overlays, kinds };
