import { PALETTES, backdrop, chars, chunky, cover, heading, lift, span, stepped } from "../kit";

// Your rooms: the avatar of the streamer comes together from sliding strips, their name is typed,
// then the share of their sessions the viewer was in counts up.

export const duration = 10;

const AVATAR = 60;

export function draw(s, card, t, { labels, covers }) {
  const pal = PALETTES.sea;
  const { name, avatar_url, share, label } = card.data.streamer;

  backdrop(s, pal);
  const top = heading(s, labels.where_listened, t, pal) - lift(s);
  const together = span(t, 1.2, 3.4);

  s.back.glow(6 + AVATAR / 2, top + AVATAR / 2, AVATAR * 1.2, [pal.b, pal.a, pal.dim], { alpha: together });

  if (t >= 1.2) {
    if (avatar_url) {
      cover(s, covers, avatar_url, 6, top, AVATAR, { mode: "tiles", amount: 1 - stepped(together, 12), pal });
    } else {
      // No picture: the initial stands in, as large as the avatar
      chunky(s, name.charAt(0).toUpperCase(), 6 + AVATAR / 2, top + 10, 7, { face: pal.hot, side: pal.a, edge: [255, 255, 255], depth: 3, align: "center" });
    }
  }

  let y = top + AVATAR + 6;
  s.front.type(name.slice(0, chars(t, 3.4)), 6, y, { size: 14, weight: 700, color: pal.hot, max: 114 });
  y += 20;

  if (share == null) {
    s.front.type(label.slice(0, chars(t, 4.4)), 6, y, { size: 4, mono: true, upper: true, spacing: 0.2, color: pal.b, max: 114 });
    return;
  }

  if (t >= 4.4) {
    // The share between its two phrases: the first above it on the left, the second under it on the right
    const phrase = { size: 5.6, mono: true, upper: true, spacing: 0.2, color: pal.b, max: 114 };
    s.front.type(labels.there_before.slice(0, chars(t, 4.4)), 6, y, phrase);

    const rise = 1 - Math.pow(1 - span(t, 5, 6.6), 3);
    chunky(s, `${Math.round(share * rise)}%`, 6, y + 8, 5, { face: pal.hot, side: pal.a, edge: [255, 255, 255], depth: 3 });

    if (t >= 6.6) s.front.type(labels.there_after.slice(0, chars(t, 6.6)), 120, y + 52, { ...phrase, align: "right" });
  }
}
