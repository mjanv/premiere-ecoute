import { PALETTES, backdrop, cover, disc } from "../wrapped/renders/pixel/kit";

// One small square picture for each feature of the home page, each in its own colours. Only one thing moves in each.

const urlOf = (urls, i) => urls[i % Math.max(1, urls.length)];

// A record that turns
function sessions(s, t, covers, urls) {
  const pal = PALETTES.ember;
  backdrop(s, pal);
  disc(s, covers, urlOf(urls, 0), Math.round(s.cols / 2), Math.round(s.h / 2), Math.floor(s.h / 2) - 2, Math.floor(t * 6) * 0.07, { pal });
}

// The months of a year, lit one after the other
const MONTHS = [14, 22, 18, 30, 25, 12, 16, 9, 28, 34, 24, 38];
function retrospectives(s, t) {
  const pal = PALETTES.sea;
  backdrop(s, pal);
  const lit = Math.floor(t * 1.5) % MONTHS.length;
  const left = Math.round((s.cols - MONTHS.length * 4 + 1) / 2);
  const foot = Math.round((s.h + Math.max(...MONTHS)) / 2);
  MONTHS.forEach((height, i) => s.rect(left + i * 4, foot - height, 3, height, i === lit ? pal.hot : pal.b));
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
