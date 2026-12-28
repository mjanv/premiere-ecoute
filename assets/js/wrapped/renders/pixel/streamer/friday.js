import { PALETTES, backdrop, chunky, span, stepped } from "../kit";
import { hex } from "../screen";
import { heading, middle, sharpen, small } from "./parts";

// The Music Friday of a streamer: the tracks they picked among the releases of each Friday. Nobody votes on them, so
// these cards tell the picks themselves. `context.friday` holds what they share: `tracks`, one `{ cover, friday, name,
// artist }` for each, in the order of the year, the dates of the `fridays`, the `sprite` with every cover, small, and the
// addresses of the `covers` for one shown large.

const key = (index) => `friday-${index}`;
// Slows down as it arrives
const settle = (k) => 1 - (1 - k) ** 3;

const dates = new Map();
// "6 mars", in the language of the page
const day = (iso, locale) => {
  if (!dates.has(iso)) dates.set(iso, new Intl.DateTimeFormat(locale || "en", { day: "numeric", month: "long" }).format(new Date(`${iso}T12:00:00`)));
  return dates.get(iso);
};

// How long the mouse rests on a cover before its picture is loaded: crossing the wall does not load them all
const REST_MS = 120;

// A cover in the box: as pixels, or its own picture when the covers are asked sharp. The one of the wall is too small
// for this size, and only stands in while the picture loads
function large(s, { friday, covers }, cover, x, y, size) {
  if (friday.large?.cover !== cover) friday.large = { cover, since: performance.now() };
  const url = friday.covers[cover];
  if (covers.sharp && performance.now() - friday.large.since > REST_MS) covers.load(url);

  const picture = covers.sharp && covers.picture(url, Math.round(size * s.unit));
  if (!picture) return friday.sprite.draw(s, cover, x, y, size, covers.sharp);
  s.front.ctx.imageSmoothingEnabled = true;
  s.front.ctx.drawImage(picture, x, y, size, size);
}

// The track under the mouse, or else the one playing, shown larger over the others with its name. `places` are the
// covers drawn: `{ index, x, y, size }`, with the side of the area that
// answers to the mouse as `reach` when it is larger. On the `whole` wall, the box tells
// which song of the year it is, and the other songs of its artists stand out.
function magnify(s, places, context, pal, whole = false) {
  const { friday, covers, pointer, playing, locale } = context;
  const under = pointer && places.find(({ x, y, size, reach = size }) => pointer.x >= x && pointer.x < x + reach && pointer.y >= y && pointer.y < y + reach);
  const place = under || places.find(({ index }) => key(index) === playing);
  if (!place) return;

  const track = friday.tracks[place.index];
  const side = 34;
  const width = 112;
  const height = side + 4;
  // Above the cover, or under it when there is no room
  const x = Math.max(6 - s.ox, Math.min(s.w + s.ox - width - 6, place.x + place.size / 2 - width / 2));
  const y = place.y - height - 4 > 8 ? place.y - height - 4 : place.y + place.size + 4;

  if (whole) {
    const others = places.filter(({ index }) => index !== place.index && friday.tracks[index].artists.some((artist) => track.artists.includes(artist)));
    for (const other of others) {
      const wide = other.size * 1.5;
      const left = Math.max(-s.ox + 1, Math.min(s.w + s.ox - wide - 1, other.x - (wide - other.size) / 2));
      const top = other.y - (wide - other.size) / 2;
      s.front.rect(left - 1, top - 1, wide + 2, wide + 2, pal.b);
      friday.sprite.draw(s, friday.tracks[other.index].cover, left, top, wide, covers.sharp);
    }
  }

  s.front.rect(place.x - 0.6, place.y - 0.6, place.size + 1.2, place.size + 1.2, pal.hot);
  friday.sprite.draw(s, track.cover, place.x, place.y, place.size, covers.sharp);
  s.front.rect(x - 0.6, y - 0.6, width + 1.2, height + 1.2, pal.hot);
  s.front.rect(x, y, width, height, pal.bg);
  large(s, context, track.cover, x + 2, y + 2, side);
  const below = s.front.block(track.name, x + side + 6, y + 4, width - side - 9, { size: 6, weight: 700, lines: 2, color: pal.hot });
  s.front.type(track.artist, x + side + 6, below + 2, small(pal, { max: width - side - 9 }));
  s.front.type(day(friday.fridays[track.friday], locale), x + side + 6, y + height - 7, small(pal, { alpha: 0.5 }));
  if (whole) s.front.type(`${place.index + 1} / ${friday.tracks.length}`, x + width - 3, y + height - 8, { size: 5, weight: 700, color: pal.b, align: "right" });
}

// --- What Music Friday is, in letters as large as the window -------------------------------------------------------

// The poster: its page, the front of the letters, their sides and their tops
const POSTER = { bg: hex("#e83e8c"), hot: hex("#fff6e6"), side: hex("#5a0f3a"), top: hex("#ffc46b") };

export const opening = {
  duration: 6,
  draw(s, card, t, { labels, blocks }) {
    backdrop(s, POSTER);
    // Two lines, or four in a window taller than wide
    const cut = labels.friday.lastIndexOf(" ");
    const lines =
      s.cols > s.h
        ? [{ text: labels.friday, share: 2 }, { text: "Music Friday", share: 3 }]
        : [labels.friday.slice(0, cut), labels.friday.slice(cut + 1), "Music", "Friday"].map((text) => ({ text, share: 1 }));

    // The letters come out of the page, then lean slowly from side to side
    const depth = 0.004 + 0.115 * settle(span(t, 0.3, 1.5));
    const angle = 0.75 + 0.3 * Math.sin(t * 0.6);
    const drawn = blocks.paint(s, lines, { depth, lean: [Math.cos(angle), Math.sin(angle)], page: POSTER.bg, side: POSTER.side, top: POSTER.top, face: POSTER.hot });
    if (!drawn) s.front.block(lines.map(({ text }) => text).join(" "), 10, 40, 300, { size: 40, weight: 700, lines: 4, color: POSTER.hot });
  },
};

// --- The year in three figures, and one column for each Friday, as high as its tracks are many -----------------------

// The colours of the poster at nightfall
const SUNSET = { bg: hex("#2e0a1c"), dim: hex("#6b1a3c"), a: hex("#ff6f9f"), b: hex("#ffc46b"), hot: hex("#fff6e6") };

export const year = {
  duration: 10,
  draw(s, card, t, context) {
    const { labels, friday, covers, clickable, locale } = context;
    const pal = SUNSET;
    backdrop(s, pal);
    heading(s, labels.friday_year, pal, t);

    // The figures count up while the columns rise
    const rise = stepped(span(t, 0.5, 4.5), 24);
    card.figures.forEach(({ value, label }, index) => {
      // On the right, each to the right edge of its column
      const x = [146, 238, 310][index];
      chunky(s, String(Math.round(value * rise)), x, 30, 3, { face: index === 1 ? pal.a : pal.b, side: pal.dim, depth: 2, align: "right" });
      s.front.type(label, x, 55, { size: 5, weight: 700, color: pal.hot, max: 66, align: "right" });
    });

    const columns = friday.fridays.map(() => []);
    friday.tracks.forEach((track, index) => columns[track.friday].push(index));
    const rows = Math.ceil(Math.max(...columns.map((column) => column.length)) / 2);

    // Two covers side by side in a column, as large as the window lets them be
    const ground = s.h - 28;
    const gap = 0.22;
    const pitch = Math.min((s.w + 2 * s.ox - 20) / columns.length, 2.2 * ((ground - 66) / rows));
    const size = (pitch * 0.92 - gap) / 2;
    const left = (s.w - pitch * columns.length) / 2;
    const places = [];

    columns.forEach((column, f) => {
      const x = left + f * pitch;
      const shown = (t - 0.5 - f * 0.08) * 45;
      column.forEach((index, i) => {
        if (i >= shown) return;
        const place = { index, x: x + (i % 2) * (size + gap), y: ground - (Math.floor(i / 2) + 1) * (size + gap), size, reach: size + gap };
        friday.sprite.draw(s, friday.tracks[index].cover, place.x, place.y, size, covers.sharp);
        clickable(key(index), place.x, place.y, place.reach);
        places.push(place);
      });

      // The month, under its first Friday
      const date = friday.fridays[f];
      if (f === 0 || date.slice(0, 7) !== friday.fridays[f - 1].slice(0, 7)) {
        const month = new Date(`${date}T12:00:00`).toLocaleDateString(locale || "en", { month: "narrow" });
        s.front.type(month, x, ground + 3, small(pal, { size: 4.6 }));
      }
    });
    magnify(s, places, context, pal);
  },
};

// --- The artists picked on the most Fridays, each with the Fridays they were there ----------------------------------

export const regulars = {
  duration: 10,
  draw(s, card, t, context) {
    const { labels, friday, covers, clickable } = context;
    const pal = PALETTES.ember;
    backdrop(s, pal);
    heading(s, labels.friday_regulars, pal, t);

    // Spread over the height, but not apart from each other in a tall window
    const room = s.h - 52;
    const pitch = Math.min(22, room / card.artists.length);
    const top = 32 + (room - pitch * card.artists.length) / 2;
    const side = Math.round(Math.min(18, pitch - 3));
    const left = 106;
    const slot = (288 - left) / friday.fridays.length;
    const places = [];

    card.artists.forEach((artist, index) => {
      // From the last to the first
      const since = t - 0.5 - (card.artists.length - 1 - index) * 0.55;
      if (since < 0) return;
      const y = Math.round(top + index * pitch);
      const line = y + side / 2;

      sharpen(s, covers, artist.cover_url, 10, y, side, since, pal);
      clickable(artist.play, 10, y, side);
      s.front.type(artist.name, 14 + side, line - 4, { size: 7.5, weight: 700, color: pal.hot, max: left - side - 20 });

      // The Fridays of the year from left to right, a cover on those they were there
      const until = since * 60;
      const mark = Math.min(slot * 1.9, side);
      friday.fridays.forEach((_date, f) => f <= until && s.front.rect(left + f * slot, line - 0.6, slot - 0.8, 1.2, pal.a, 0.8));
      artist.picks.forEach((pick) => {
        const f = friday.tracks[pick].friday;
        if (f > until) return;
        const place = { index: pick, x: left + (f + 0.5) * slot - mark / 2, y: line - mark / 2, size: mark };
        friday.sprite.draw(s, friday.tracks[pick].cover, place.x, place.y, mark, covers.sharp);
        clickable(key(pick), place.x, place.y, mark);
        places.push(place);
      });
      s.front.type(String(artist.count), 310, line - 5.5, { size: 11, weight: 700, color: pal.b, align: "right" });
    });
    s.front.type(labels.fridays, 310, 20, small(pal, { align: "right" }));
    magnify(s, places, context, pal);
  },
};

// --- The artists few people follow yet, picked again and again ------------------------------------------------------

export const littleKnown = {
  duration: 9,
  draw(s, card, t, { labels, covers, clickable, locale }) {
    const pal = PALETTES.plum;
    const dy = middle(s);
    backdrop(s, pal);
    s.back.glow(160, 100 + dy, 170, [pal.a, pal.dim], { alpha: 0.5 });
    heading(s, labels.friday_little_known, pal, t);

    card.artists.forEach((artist, index) => {
      const x = 10 + (index % 3) * 103;
      const y = 36 + dy + Math.floor(index / 3) * 62;
      const since = t - 0.5 - index * 0.45;

      sharpen(s, covers, artist.cover_url, x, y, 46, since, pal);
      clickable(artist.play, x, y, 46);
      if (since < 0.3) return;
      const below = s.front.block(artist.name, x + 51, y + 1, 46, { size: 7.5, weight: 700, lines: 2, color: pal.hot });
      s.front.type(`${artist.count} ${labels.fridays}`, x + 51, below + 2, { size: 5.4, weight: 700, color: pal.b, max: 46 });
      s.front.type(artist.followers.toLocaleString(locale || "en"), x + 51, y + 33, small(pal, { size: 4.6, alpha: 0.9 }));
      s.front.type(labels.followers, x + 51, y + 39.5, small(pal, { size: 3.4, alpha: 0.6, max: 46 }));
    });
  },
};

// --- The shortest track and the longest: two clocks that start together ----------------------------------------------

const RUN_S = 1.8;
const clock = (seconds) => `${Math.floor(seconds / 60)}:${String(Math.floor(seconds % 60)).padStart(2, "0")}`;

export const extremes = {
  duration: 9,
  draw(s, card, t, { labels, covers, clickable }) {
    const pal = PALETTES.ember;
    const dy = middle(s);
    backdrop(s, pal);
    heading(s, labels.friday_extremes, pal, t);

    const longest = Math.max(...card.tracks.map((track) => track.seconds));
    const now = span(t, 0.6, 0.6 + RUN_S) * longest;
    card.tracks.forEach((track, index) => {
      const y = 36 + dy + index * 62;
      const played = Math.min(now, track.seconds);

      sharpen(s, covers, track.cover_url, 10, y, 40, t - 0.1 - index * 0.2, pal);
      clickable(track.play, 10, y, 40);
      s.front.block(track.name, 57, y + 3, 125, { size: 10, weight: 700, lines: 2, color: pal.hot });
      s.front.type(track.artist, 57, y + 30, small(pal, { size: 4.4, max: 125 }));
      chunky(s, clock(played), 308, y + 6, 4, { face: played === track.seconds ? pal.hot : pal.b, side: pal.dim, depth: 2, align: "right" });
      s.dither(10, y + 46, 300, 4, null, pal.dim, 0.5);
      s.rect(10, y + 46, (300 * played) / longest, 4, pal.b);
    });
  },
};

// --- Every track on a wall, in the order of the year, and the filters under it --------------------------------------

const WALL_TOP = 10;
// The filters fit on a line, but in a window taller than wide they are twice as large, on several lines
const tall = (s) => s.cols <= s.h;
const wallFoot = (s) => (tall(s) ? 100 : 32);
// What is left of a cover its filter leaves out, and how long it takes to fade
const FADED = 0.1;
const FADE_S = 0.35;

// The places of the tracks on the wall, from side to side
function layout(s, count) {
  const width = s.w + 2 * s.ox;
  const height = s.h - WALL_TOP - wallFoot(s);
  const ideal = Math.sqrt((count * width) / height);
  // The number of columns that makes the covers most square and leaves the fewest places empty at the end
  const flaw = ([per, rows]) => 6 * Math.abs((width / per) * (rows / height) - 1) + (per * rows - count) / per;
  const [per, rows] = Array.from({ length: 13 }, (_, i) => Math.max(1, Math.round(ideal) + i - 6))
    .map((columns) => [columns, Math.ceil(count / columns)])
    .sort((a, b) => flaw(a) - flaw(b))[0];
  const w = width / per;
  const h = height / rows;

  return Array.from({ length: count }, (_, i) => ({
    index: i,
    x: (i % per) * w - s.ox,
    y: WALL_TOP + Math.floor(i / per) * h,
    size: Math.min(w, h),
    // Up to the next cover, without a gap
    reach: Math.max(w, h),
  }));
}

// The filters, the chosen one filled, each with how many tracks it keeps
function filters(s, t, { friday, labels, button }, pal) {
  const k = tall(s) ? 2 : 1;
  const style = { size: 5 * k, weight: 700 };
  const pad = 3.2 * k;
  const lines = [[]];
  let room = s.w;
  for (const [name, label] of labels.friday_filters) {
    const count = String(name === "all" ? friday.tracks.length : friday.tracks.filter((track) => track.filters.includes(name)).length);
    const wide = s.front.measure(label, style);
    const width = wide + 3 * k + s.front.measure(count, style) + 2 * pad;
    if (width > room) {
      lines.push([]);
      room = s.w;
    }
    room -= width;
    lines.at(-1).push({ name, label, count, wide, width });
  }

  lines.forEach((line, i) => {
    let x = (s.w - line.reduce((sum, { width }) => sum + width, 0)) / 2;
    const y = s.h - wallFoot(s) + 4 + i * 10 * k;
    for (const { name, label, count, wide, width } of line) {
      const chosen = name === (friday.filter || "all");
      if (chosen) s.front.rect(x, y, width, 10 * k, pal.b);
      s.front.type(label, x + pad, y + 2.6 * k, { ...style, color: chosen ? pal.bg : pal.hot });
      s.front.type(count, x + pad + wide + 3 * k, y + 2.6 * k, { ...style, color: chosen ? pal.bg : pal.b, alpha: chosen ? 0.65 : 0.8 });
      const choose = () => {
        // Chosen again, a filter lets every track come back
        const filter = name === "all" || chosen ? null : name;
        if (filter === friday.filter) return;
        friday.before = friday.filter;
        friday.filter = filter;
        friday.changed = t;
      };
      button(choose, x, y, width, 10 * k);
      x += width;
    }
  });
}

export const wall = {
  duration: 8,
  draw(s, card, t, context) {
    const { friday, covers, reduced } = context;
    const pal = SUNSET;
    backdrop(s, pal);

    friday.filter ??= null;
    const laid = `${s.cols}|${s.h}`;
    if (friday.laid !== laid) {
      friday.laid = laid;
      friday.layout = layout(s, friday.tracks.length);
    }

    // Every cover keeps its place: those the filter leaves out fade
    const since = t - friday.changed;
    const k = !reduced && since >= 0 && since < FADE_S ? since / FADE_S : 1;
    const kept = (filter, { index }) => !filter || friday.tracks[index].filters.includes(filter);
    const opacity = (filter, place) => (kept(filter, place) ? 1 : FADED);
    const { ctx } = s.front;
    friday.layout.forEach((place) => {
      const { index, x, y, size, reach } = place;
      ctx.globalAlpha = opacity(friday.filter, place) * k + opacity(friday.before, place) * (1 - k);
      friday.sprite.draw(s, friday.tracks[index].cover, x, y, size, covers.sharp);
      if (kept(friday.filter, place)) context.clickable(key(index), x, y, reach);
    });
    ctx.globalAlpha = 1;
    // A click on a faded cover does not turn the page
    context.button(null, -s.ox, WALL_TOP, s.w + 2 * s.ox, s.h - WALL_TOP - wallFoot(s));

    filters(s, t, context, pal);
    magnify(s, friday.layout.filter((place) => kept(friday.filter, place)), context, pal, true);
  },
};
