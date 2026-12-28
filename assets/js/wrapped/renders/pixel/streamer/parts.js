import { chars, cover } from "../kit";

// What the cards of a streamer have in common.

// How far the body of a card moves down from where it sits on a card 180 rows high. Never up: on a shorter
// card it would run into the headings.
export const middle = (s) => Math.max(0, Math.round((s.h - 180) / 2));

export const small = (pal, extra = {}) => ({ size: 3.8, mono: true, upper: true, spacing: 0.2, color: pal.hot, alpha: 0.72, ...extra });
export const heading = (s, text, pal, t) => s.front.type(text.slice(0, chars(t, 0.1, 40)), 10, 12, { size: 10, weight: 700, color: pal.hot });

// A cover sharpening from one block to its full mosaic, `since` seconds after it starts; then to the picture itself
// when the covers are asked sharp
export function sharpen(s, covers, url, x, y, size, since, pal) {
  if (since < 0) return s.dither(x, y, size, size, null, pal.dim, 0.5);
  const res = [1, 2, 4, 8, 16, 64][Math.min(5, Math.floor(since / 0.12))];
  const picture = covers.sharp && res === 64 && covers.picture(url, size * s.unit);
  if (picture) return s.picture(picture, Math.round(x), Math.round(y), size);
  cover(s, covers, url, x, y, size, { res, pal });
}
