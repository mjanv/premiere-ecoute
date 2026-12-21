import { backdrop, chars, cover, disc, heading, score, span, stepped } from "../kit";

// A ranked list down to the fifth place, from `first` (the second by default, after a card for the first):
// a rank, a cover (or a small record), a name and a score, one row at a time.

export function ranked(s, entries, t, { pal, covers, label, records = false, first = 2 }) {
  backdrop(s, pal);
  const top = heading(s, label, t, pal);
  const rows = 6 - first;
  const row = Math.min(46, Math.floor((s.h - top - 14) / rows));
  // The picture, the rank and the score fill the row under its divider: 30 high, less when five rows share the card
  const size = Math.min(30, row - 6);
  const k = size / 30;
  // The text follows the picture; in a short row, it keeps clear of the score at its foot
  const x = 25 + size;
  const width = 120 - x - (size < 30 ? 23 : 0);

  entries.slice(0, rows).forEach((entry, index) => {
    const since = t - 1 - index * 1.5;
    if (since < 0) return;

    const y = top + index * row;
    s.front.rect(6, y - 3.5, 114, 0.3, pal.hot, 0.28);
    s.front.type(String(index + first), 6, y + 7 * k, { size: 15 * k, weight: 700, color: pal.b });

    if (records) disc(s, covers, entry.cover_url, 19 + size / 2, y + size / 2, size / 2, Math.floor(t * 10) * 0.35, { pal, hole: 1 });
    else cover(s, covers, entry.cover_url, 19, y, size, { mode: "tiles", amount: 1 - stepped(span(since, 0, 0.9), 6), pal });

    const below = s.front.block(entry.name, x, y + 0.5, width, { size: 6.6, weight: 700, lines: 2, color: pal.hot, shown: chars(since, 0.5) });
    if (entry.artist) {
      s.front.type(entry.artist.slice(0, chars(since, 0.9)), x, below + 1.5, { size: 3.4, mono: true, upper: true, spacing: 0.2, color: pal.hot, alpha: 0.62, max: width });
    }

    if (since >= 1.1) {
      const style = { size: 5.4, mono: true, weight: 700 };
      const box = s.front.measure(score(entry.score), style) + 3.4;
      s.front.rect(120 - box, y + size - 8.6, box, 8.6, pal.b);
      s.front.type(score(entry.score), 118.3, y + size - 7, { ...style, color: pal.bg, align: "right" });
    }
  });
}
