// The type of the loud type demo (`priv/demos/loud-type.html`), held still and on one line: condensed heavy
// italics in loud inks, a second ink printed off register underneath, then some of the demo's print noise
// (rough edges, blotchy and missing ink, a few bands of rows slipped sideways, hairs on the glass).

const COLORS = ["#ff1fe0", "#ff5a0a", "#ff1f55"];
const SQUEEZE = 0.58; // horizontal squeeze that makes the type condensed
const SLANT = -0.1;
const SLIPS = 4; // bands of rows slipped sideways
const HAIRS = 7;

// Whether the font is there: asked until it is, since the browser takes its time to answer
let there = false;
const ready = () => (there ||= document.fonts.check(font(16)));

const font = (size) => `800 ${size}px "Bricolage Grotesque", "Arial Narrow", Impact, sans-serif`;

// A number from 0 to 1 that depends only on its arguments: the noise is the same at every frame
const random = (i, k) => {
  const v = Math.sin(i * 127.1 + k * 311.7) * 43758.5453;
  return v - Math.floor(v);
};

// The last two words apart, the others together: one ink each
const inked = (text) => {
  const words = text.toUpperCase().split(/\s+/).filter(Boolean);
  return [words.slice(0, -2).join(" "), ...words.slice(-2)].filter(Boolean);
};

// The width of some words on one line, and of the space between them, for a font of 100 pixels
function measure(parts) {
  const ctx = document.createElement("canvas").getContext("2d");
  ctx.font = font(100);
  const gap = ctx.measureText(" ").width;
  const widths = parts.map((part) => ctx.measureText(part).width);
  return { gap, widths, total: widths.reduce((sum, w) => sum + w, 0) + gap * (parts.length - 1) };
}

// The pixels of a print are read back: its canvas stays in memory rather than on the graphics card
const inMemory = (canvas) => canvas.getContext("2d", { willReadFrequently: true });

// Words on one line, `scale` times a font of 100 pixels, on a canvas of their own with `pad` pixels on each side;
// `first` is the ink of the first, among `colors`
function print(parts, scale, first = 0, pad = 0, colors = COLORS) {
  const { gap, widths, total } = measure(parts);
  const size = 100 * scale;
  const canvas = document.createElement("canvas");
  canvas.width = Math.ceil(total * SQUEEZE * 1.06 * scale + 2 * pad);
  canvas.height = Math.ceil(size * 1.1);

  const ctx = inMemory(canvas);
  ctx.font = font(100);
  ctx.textBaseline = "middle";
  let x = (canvas.width - total * SQUEEZE * scale) / 2;
  parts.forEach((part, i) => {
    for (const [offset, ink, alpha] of [[size * 0.035, first + i + 1, 0.6], [0, first + i, 1]]) {
      ctx.save();
      ctx.translate(x + offset, canvas.height / 2 + offset * 0.8);
      ctx.transform(1, 0, SLANT, 1, 0, 0);
      ctx.scale(SQUEEZE * scale, scale);
      ctx.globalAlpha = alpha;
      ctx.fillStyle = colors[ink % colors.length];
      ctx.fillText(part, 0, 0);
      ctx.restore();
    }
    x += (widths[i] + gap) * SQUEEZE * scale;
  });
  return canvas;
}

// The noise of the print, cell by cell of `grain` pixels: `rough` is how many cells the edges are off by, `slipping` how
// far bands of rows slip, `wear` how much ink is missing. It pauses after each row of cells, for whoever prints ahead between two frames.
function* grime(canvas, grain, { slipping = 0.12, rough = 1, wear = 1 } = {}) {
  const { width, height } = canvas;
  const worn = document.createElement("canvas");
  [worn.width, worn.height] = [width, height];
  const ctx = worn.getContext("2d");
  const source = new Uint32Array(inMemory(canvas).getImageData(0, 0, width, height).data.buffer);
  const image = ctx.createImageData(width, height);
  const out = new Uint32Array(image.data.buffer);
  const slips = Array.from({ length: SLIPS }, (_, k) => ({
    from: random(k, 1) * height,
    size: grain * (1 + random(k, 2) * 4),
    by: Math.round((random(k, 3) - 0.5) * height * slipping),
  }));
  const slipOf = (y) => slips.find((band) => y >= band.from && y < band.from + band.size)?.by || 0;

  for (let top = 0, row = 0; top < height; top += grain, row++) {
    const bottom = Math.min(height, top + grain);
    const offsets = Array.from({ length: bottom - top }, (_, j) => slipOf(top + j));
    for (let left = 0, column = 0; left < width; left += grain, column++) {
      const cell = row * 4099 + column;
      // Rough edges: each cell takes its ink from a neighbour
      const dx = Math.round((random(cell, 4) - 0.5) * grain * 2 * rough);
      const dy = Math.round((random(cell, 5) - 0.5) * grain * 2 * rough);
      // Broad blotches of weak ink, fine grain, and a few holes
      const blotch = random(Math.floor(row / 9) * 4099 + Math.floor(column / 9), 6);
      const full = random(cell, 7) < 0.035 ? 0.15 : (0.72 + 0.28 * blotch) * (0.82 + 0.18 * random(cell, 8));
      const ink = 1 - wear * (1 - full);
      const right = Math.min(width, left + grain);
      for (let y = top; y < bottom; y++) {
        const line = Math.min(height - 1, Math.max(0, y + dy)) * width;
        for (let x = left; x < right; x++) {
          const from = source[line + Math.min(width - 1, Math.max(0, x + offsets[y - top] + dx))];
          if (!(from >>> 24)) continue;
          out[y * width + x] =
            ((from & 0xff000000) | (((from >>> 16) & 255) * ink << 16) | (((from >>> 8) & 255) * ink << 8) | ((from & 255) * ink)) >>> 0;
        }
      }
    }
    yield;
  }
  ctx.putImageData(image, 0, 0);
  return worn;
}

// Printed once for a size of the card, then copied at every frame
const printed = new Map();
// While a scene is rehearsed, what it would print is noted here instead
let noted = null;
const BLANK = document.createElement("canvas");

const once = (s, key, make, noise) => {
  const id = `${key}|${s.unit}|${ready()}`;
  if (printed.has(id)) return printed.get(id);

  const job = () => grime(make(), Math.max(2, Math.round(s.unit / 3)), noise);
  if (noted) {
    noted.set(id, job);
    return BLANK;
  }
  const printing = job();
  let step = printing.next();
  while (!step.done) step = printing.next();
  printed.set(id, step.value);
  return step.value;
};

// Prints ahead all that `draw(stage, t)` shows at some `times`, in order, so that no frame has to stop for it: a print
// takes longer than a frame lasts. Goes on a little at each `next()`.
export function* rehearse(s, draw, times) {
  const stage = { unit: s.unit, h: s.h, front: { ctx: document.createElement("canvas").getContext("2d") } };
  for (const t of times) {
    const jobs = (noted = new Map());
    try {
      draw(stage, t);
    } finally {
      noted = null;
    }
    for (const [id, job] of jobs) {
      const print = yield* job();
      if (!printed.has(id)) printed.set(id, print);
    }
    yield;
  }
}

// The font of the loud type, which the page loads only once something uses it
export const loudFont = () => document.fonts.load(font(16), "A").catch(() => {});

// Hairs on the glass
function hairs(s) {
  const ctx = s.front.ctx;
  ctx.save();
  ctx.strokeStyle = "rgba(255,255,255,0.3)";
  ctx.lineWidth = 0.3;
  for (let i = 0; i < HAIRS; i++) {
    const x = random(i, 9) * 320;
    const y = random(i, 10) * s.h;
    ctx.beginPath();
    ctx.moveTo(x, y);
    ctx.quadraticCurveTo(x + (random(i, 11) - 0.5) * 24, y + (random(i, 12) - 0.5) * 24, x + (random(i, 13) - 0.5) * 30, y + (random(i, 14) - 0.5) * 30);
    ctx.stroke();
  }
  ctx.restore();
}

// Units of a font of 100 between two characters of a reel, and height of the window they pass through
const PITCH = 100;
const WINDOW = 92;
const ACCENT = 16;
// Characters a reel shows in a second
const SPEED = 10;
const LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZ";
const DIGITS = "0123456789";

// The reels of a line that ends as `text`: one for each letter and digit, placed as the line reads when they stop.
// `inks` gives the ink of each word.
const lines = new Map();
function layout(text, inks) {
  const key = `${text}|${ready()}`;
  if (!lines.has(key)) {
    const words = text.toUpperCase().split(/\s+/).filter(Boolean);
    const gap = measure(["A"]).gap * 1.4;
    const digit = Math.max(...measure([...DIGITS]).widths);
    const cells = [];
    let x = 0;
    words.forEach((word, w) => {
      if (w) x += gap;
      const { widths } = measure([...word]);
      [...word].forEach((character, i) => {
        // Every digit takes the width of the widest: nothing moves when they change
        const width = DIGITS.includes(character) ? digit : widths[i];
        cells.push({ character, ink: inks ? inks[w] : Math.max(0, w - words.length + 3), center: x + width / 2 });
        x += width;
      });
    });
    const scale = 304 / (x * SQUEEZE * 1.06);
    cells.forEach((cell) => (cell.center = 160 + (cell.center - x / 2) * SQUEEZE * scale));
    lines.set(key, { cells, scale });
  }
  return lines.get(key);
}

// One character of a line, printed once
function glyph(s, character, ink, scale, x, y, grow = 1) {
  const size = scale * s.unit;
  stamp(s, once(s, `glyph|${character}|${ink}|${size}`, () => print([character], size, ink, 10 * size)), x, y, grow);
}

// A line whose letters appear one by one, `every` seconds
export function typed(s, text, y, t, every) {
  const { cells, scale } = layout(text);
  cells.slice(0, Math.floor(t / every) + 1).forEach(({ character, ink, center }) => glyph(s, character, ink, scale, center, y));
  hairs(s);
}

// Seconds the words around the reels take to roll over
const ROLL = 0.35;

const isDigit = (cell) => DIGITS.includes(cell.character);

// A line whose characters all spin like reels from `start` seconds, and stop dead one after the other, the last one
// at `stop`, `apart` seconds between two when there is time. Until then it reads `before`, or nothing without it: its
// letters become those of `text` in order, its digits the digits, and they move to their new place as they start.
// `scale` and `dy` move the line.
export function reels(s, text, y, t, { start, stop, apart, before, inks }, { scale: grown = 1, dy = 0 } = {}) {
  const { cells, scale } = layout(text, inks);
  if (!before && t < start) return;
  const old = before && layout(before, inks);
  // What each reel starts from. What finds no reel leaves
  const waiting = { digits: old?.cells.filter(isDigit) || [], letters: old?.cells.filter((cell) => !isDigit(cell)) || [] };
  const froms = cells.map((cell) => waiting[isDigit(cell) ? "digits" : "letters"].shift());
  const leaving = old ? old.cells.filter((cell) => !froms.includes(cell)) : [];
  const rolled = old ? 1 - (1 - Math.min(1, Math.max(0, t - start) / ROLL)) ** 3 : 1;
  const tallest = Math.max(scale, old?.scale || 0);
  const between = Math.min(apart, (stop - start - 0.5) / Math.max(1, cells.length - 1));
  const ctx = s.front.ctx;

  ctx.save();
  ctx.translate(160, y + dy);
  ctx.scale(grown, grown);
  ctx.translate(-160, -y);
  ctx.beginPath();
  // Room above for the accents
  ctx.rect(0, y - (WINDOW / 2 + ACCENT) * tallest, 320, (WINDOW + ACCENT) * tallest);
  ctx.clip();

  // From one line to the other: out by the top, in from below
  const roll = (WINDOW + 2 * ACCENT) * tallest;
  if (rolled < 1) leaving.forEach(({ character, ink, center }) => glyph(s, character, ink, old.scale, center - SLANT * roll * rolled, y - roll * rolled));

  cells.forEach(({ character, ink, center }, i) => {
    // The reels lean like the type
    const show = (shown, drop, x = center, grow = 1, tint = ink) => glyph(s, shown, tint, scale, x + SLANT * drop, y + drop, grow);
    const from = froms[i];
    const x = from ? from.center + (center - from.center) * rolled : center;
    const grow = from ? 1 + (old.scale / scale - 1) * (1 - rolled) : 1;
    const end = stop - (cells.length - 1 - i) * between;
    const steps = Math.max(4, Math.round((end - start) * SPEED));
    const progress = Math.min(1, Math.max(0, (t - start) / (end - start)));
    // It still runs when it is stopped, and rebounds: the ear hears the stop, the eye has to see it
    const rebound = t > end ? 0.16 * Math.exp(-9 * (t - end)) * Math.sin(26 * (t - end)) : 0;
    const position = steps * (0.5 * progress + 0.5 * (1 - (1 - progress) ** 2)) + rebound;

    // What the reel carries: where it starts, anything, then where it stops
    const wheel = DIGITS.includes(character) ? DIGITS : LETTERS;
    const at = (k) => (k === steps ? character : k === 0 && old ? from?.character : wheel[Math.floor(random(k * 31 + i, 21) * wheel.length)]);
    // Still, it shows what it stands on: its neighbours would peek in the room left for the accents
    const shown = t <= start ? [0] : t >= end ? [steps] : [Math.floor(position), Math.floor(position) + 1];
    for (const k of shown) {
      const drop = (position - k) * PITCH * scale * grow;
      if (Math.abs(drop) < ((PITCH + WINDOW) / 2 + ACCENT) * tallest && at(k)) show(at(k), drop, x, grow, k === 0 && from ? from.ink : ink);
    }
  });
  ctx.restore();
  hairs(s);
}

// Words as large as a box of `width` by `height` lets them be, centred on (x, y); on two lines when they are long.
// `scale`, `turn` and `alpha` move them. The end of the text between asterisks takes the next ink, among `colors`.
const LONG = 24;
export function shout(s, text, { x = 160, y, width = 290, height = 90, scale = 1, turn = 0, alpha = 1, ink = 0, colors = COLORS }) {
  const [plain, marked = ""] = text.toUpperCase().split("*");
  const wordsOf = (part) => part.split(/\s+/).filter(Boolean);
  const words = [...wordsOf(plain), ...wordsOf(marked)];
  let lines = [words.join(" ")];
  if (lines[0].length > LONG) {
    // Cut where the longest of the two is the shortest
    const cuts = words.slice(1).map((_, i) => [words.slice(0, i + 1).join(" "), words.slice(i + 1).join(" ")]);
    lines = cuts.sort((one, two) => Math.max(...one.map((l) => l.length)) - Math.max(...two.map((l) => l.length)))[0];
  }

  // Each line in its two inks: the words before the mark, then the others
  let left = wordsOf(plain).length;
  const inks = lines.map((line) => {
    const own = line.split(" ");
    const before = own.splice(0, left);
    left -= before.length;
    return { parts: [before, own].filter((part) => part.length).map((part) => part.join(" ")), first: before.length ? ink : ink + 1 };
  });

  const canvas = once(s, `${lines.join("/")}|${width}|${height}|${ink}|${colors}`, () => {
    const widest = Math.max(...lines.map((line) => measure([line]).total));
    const fit = Math.min(width / (widest * SQUEEZE * 1.06), height / (80 * lines.length)) * s.unit;
    const printed = inks.map(({ parts, first }) => print(parts, fit, first, 4 * s.unit, colors));
    if (printed.length === 1) return printed[0];

    const both = document.createElement("canvas");
    const step = 88 * fit;
    both.width = Math.max(...printed.map((one) => one.width));
    both.height = Math.ceil(printed[0].height + step);
    const ctx = inMemory(both);
    printed.forEach((one, i) => ctx.drawImage(one, (both.width - one.width) / 2, i * step));
    return both;
    // Small type on a tall canvas: rows slipped as far as on one line would tear it
  }, { slipping: lines.length > 1 ? 0.015 : undefined });
  stamp(s, canvas, x, y, scale, turn, alpha);
}

function stamp(s, canvas, x, y, scale = 1, turn = 0, alpha = 1) {
  const ctx = s.front.ctx;
  const [width, height] = [canvas.width / s.unit, canvas.height / s.unit];
  ctx.save();
  ctx.globalAlpha = alpha;
  ctx.translate(x, y);
  ctx.rotate(turn);
  ctx.scale(scale, scale);
  ctx.drawImage(canvas, -width / 2, -height / 2, width, height);
  ctx.restore();
}

// Three words at most one under the other, from the left edge `x`, as large as `width` and the card allow. `scaleOf`
// gives the scale of each, 0 to leave it out.
export function stacked(s, text, x, width, scaleOf) {
  const parts = inked(text);
  const widest = Math.max(...parts.map((part) => measure([part]).total)) * SQUEEZE * 1.06;
  // Units of the card for a font of 100 pixels
  const scale = Math.min(width / widest, (s.h * 0.8) / (parts.length * 90));
  const line = 90 * scale;

  parts.forEach((part, i) => {
    const grown = scaleOf(i, parts.length);
    if (!grown) return;
    const canvas = once(s, `${text}|${i}|${width}`, () => print([part], scale * s.unit, i));
    stamp(s, canvas, x + canvas.width / s.unit / 2, s.h / 2 + (i - (parts.length - 1) / 2) * line, grown);
  });
  hairs(s);
}

// A web address in the letters of the type at their own width, upright, worn in its ink but not at its edges. Its case is kept since a path
// depends on it. Centred on `x`, its top at `y`, at most `size` high and `max` wide; the path takes a second ink.
// Returns its width and height.
export function address(s, text, x, y, { size, max, color }) {
  const canvas = once(
    s,
    `address|${text}|${size}|${max}`,
    () => {
      const cut = text.includes("/") ? text.indexOf("/") : text.length;
      const parts = [text.slice(0, cut), text.slice(cut)];
      const { widths } = measure(parts);
      const scale = Math.min(size / 100, max / (widths[0] + widths[1])) * s.unit;

      const canvas = document.createElement("canvas");
      canvas.width = Math.ceil((widths[0] + widths[1]) * scale);
      canvas.height = Math.ceil(110 * scale);
      const ctx = inMemory(canvas);
      ctx.textBaseline = "middle";
      ctx.translate(0, canvas.height / 2);
      ctx.scale(scale, scale);
      ctx.font = font(100);
      ctx.fillStyle = `rgb(${color.join(",")})`;
      ctx.fillText(parts[0], 0, 0);
      ctx.fillStyle = COLORS[1];
      ctx.fillText(parts[1], widths[0], 0);
      return canvas;
    },
    { slipping: 0, rough: 0, wear: 0.75 },
  );
  const [width, height] = [canvas.width / s.unit, canvas.height / s.unit];
  stamp(s, canvas, x, y + height / 2);
  return { width, height };
}
