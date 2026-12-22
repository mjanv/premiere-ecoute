import { PALETTES, backdrop, clamp, cover, disc, hash, span } from "../wrapped/renders/pixel/kit";

// One small square picture for each feature of the home page, each in its own colours. Only one thing happens in each.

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
  const above = Object.create(s);
  above.px = (x, y, color) => y < foot && s.px(x, y, color);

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

export const FEATURES = { sessions, retrospectives, collections };
