import { PALETTES, backdrop, chars, chunky, cover, heading, lift, score, span, stepped } from "../kit";

// Best run: the cover of the album comes together from tiles, then the three tracks of the run land one
// after the other, as they were played, and their average counts up.

export const duration = 10;

const small = (pal, extra = {}) => ({ size: 3.6, mono: true, upper: true, spacing: 0.2, color: pal.b, ...extra });

export function draw(s, card, t, { labels, covers }) {
  const pal = PALETTES.plum;
  const { album, tracks, average } = card.data;

  backdrop(s, pal);
  const top = heading(s, labels.best_run, t, pal) - lift(s);

  // The cover on the left, the album beside it; on a short screen the cover and the average shrink to leave
  // room for every track above the footer
  const scale = s.h < 250 ? 4 : 5;
  const below = 12 + tracks.length * 13 + 9 + scale * 8 + 18;
  const size = Math.round(Math.max(36, Math.min(54, s.h - top - below)));
  s.back.glow(6 + size / 2, top + size / 2, size * 1.3, [pal.b, pal.a, pal.dim], { alpha: span(t, 0.6, 2) });
  if (t >= 0.6) cover(s, covers, album.cover_url, 6, top, size, { mode: "tiles", amount: 1 - stepped(span(t, 0.6, 2.2), 8), pal });

  const x = 6 + size + 6;
  const end = s.front.block(album.name, x, top, 120 - x, { size: 7.4, weight: 700, lines: 4, color: pal.hot, shown: chars(t, 1.6) });
  if (album.artist) s.front.type(album.artist.slice(0, chars(t, 2.2)), x, end + 1.5, small(pal, { max: 120 - x }));

  // The tracks, one row each: their number on the album, their name, the viewer's score
  let y = top + size + 12;
  tracks.forEach((track, index) => {
    const since = t - 2.8 - index * 0.7;
    if (since < 0) return;

    s.front.rect(6, y - 3, 114, 0.3, pal.hot, 0.28);
    s.front.type(String(track.number).padStart(2, "0"), 6, y + 1, { size: 5, mono: true, weight: 700, color: pal.b });
    // One line each, cut to fit: five rows must stay above the footer
    s.front.type(track.name.slice(0, chars(since, 0)), 19, y, { size: 6.4, weight: 700, color: pal.hot, max: 80 });
    s.front.type(score(track.score), 120, y + 1, { size: 5, mono: true, weight: 700, color: pal.hot, align: "right" });
    y += 13;
  });

  // Their average, big
  if (t >= 5.2) {
    s.front.type(labels.run_average.slice(0, chars(t, 5.2)), 6, y + 2, small(pal));
    const rise = stepped(span(t, 5.4, 6.6), 10);
    chunky(s, score(average * rise), 6, y + 9, scale, { face: pal.hot, side: pal.a, edge: [255, 255, 255], depth: 3 });
  }
}
