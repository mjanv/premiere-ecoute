// The type of the loud type demo (`priv/demos/loud-type.html`), held still and on one line: condensed heavy
// italics in loud inks, a second ink printed off register underneath, then some of the demo's print noise
// (rough edges, blotchy and missing ink, a few bands of rows slipped sideways, hairs on the glass).

const COLORS = ["#ff1fe0", "#ff5a0a", "#ff1f55"];
const SQUEEZE = 0.58; // horizontal squeeze that makes the type condensed
const SLANT = -0.1;
const SLIPS = 4; // bands of rows slipped sideways
const HAIRS = 7;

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

// Words on one line, `scale` times a font of 100 pixels, on a canvas of their own with `pad` pixels on each side;
// `first` is the ink of the first
function print(parts, scale, first = 0, pad = 0) {
  const { gap, widths, total } = measure(parts);
  const size = 100 * scale;
  const canvas = document.createElement("canvas");
  canvas.width = Math.ceil(total * SQUEEZE * 1.06 * scale + 2 * pad);
  canvas.height = Math.ceil(size * 1.1);

  const ctx = canvas.getContext("2d");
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
      ctx.fillStyle = COLORS[ink % COLORS.length];
      ctx.fillText(part, 0, 0);
      ctx.restore();
    }
    x += (widths[i] + gap) * SQUEEZE * scale;
  });
  return canvas;
}

// The noise of the print, cell by cell of `grain` pixels
function grime(canvas, grain) {
  const ctx = canvas.getContext("2d");
  const { width, height } = canvas;
  const source = ctx.getImageData(0, 0, width, height);
  const out = ctx.createImageData(width, height);
  const slips = Array.from({ length: SLIPS }, (_, k) => ({
    from: random(k, 1) * height,
    size: grain * (1 + random(k, 2) * 4),
    by: Math.round((random(k, 3) - 0.5) * height * 0.12),
  }));

  for (let y = 0; y < height; y++) {
    const slip = slips.find((band) => y >= band.from && y < band.from + band.size)?.by || 0;
    const row = Math.floor(y / grain);
    for (let x = 0; x < width; x++) {
      const column = Math.floor(x / grain);
      const cell = row * 4099 + column;
      // Rough edges: each cell takes its ink from a neighbour
      const sx = Math.min(width - 1, Math.max(0, x + slip + Math.round((random(cell, 4) - 0.5) * grain * 2)));
      const sy = Math.min(height - 1, Math.max(0, y + Math.round((random(cell, 5) - 0.5) * grain * 2)));
      const from = (sy * width + sx) * 4;
      // Broad blotches of weak ink, fine grain, and a few holes
      const blotch = random(Math.floor(row / 9) * 4099 + Math.floor(column / 9), 6);
      const ink = random(cell, 7) < 0.035 ? 0.15 : (0.72 + 0.28 * blotch) * (0.82 + 0.18 * random(cell, 8));
      const to = (y * width + x) * 4;
      for (let c = 0; c < 3; c++) out.data[to + c] = source.data[from + c] * ink;
      out.data[to + 3] = source.data[from + 3];
    }
  }
  ctx.putImageData(out, 0, 0);
  return canvas;
}

// Printed once for a size of the card, then copied at every frame
const printed = new Map();
const once = (s, key, make) => {
  const id = `${key}|${s.unit}|${document.fonts.check(font(16))}`;
  if (!printed.has(id)) printed.set(id, grime(make(), Math.max(2, Math.round(s.unit / 3))));
  return printed.get(id);
};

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

// The words on one line across the card, centred on the height `y`, on its type layer
export function loud(s, text, y) {
  const parts = inked(text);
  const canvas = once(s, text, () => print(parts, (304 * s.unit) / (measure(parts).total * SQUEEZE * 1.06)));
  const height = canvas.height / s.unit;
  s.front.ctx.drawImage(canvas, 8, y - height / 2, canvas.width / s.unit, height);
  hairs(s);
}

// The reels of the year: how long the old one stays, then when each stops, the last one the longest
const HOLD = 2.5;
const SPIN = 1.6;
const NEXT_REEL = 0.55;
// Units of a font of 100 between two digits of a reel, and height of the window they pass through
const PITCH = 100;
const WINDOW = 92;

// Where the reels of a year end, in the words of each language: always their last word
const layouts = new Map();
function layout(text) {
  const key = `${text}|${document.fonts.check(font(16))}`;
  if (!layouts.has(key)) {
    const parts = inked(text);
    const year = parts.pop();
    const lead = measure(parts);
    // Every digit takes the width of the widest: nothing moves when they change
    const cell = Math.max(...measure([..."0123456789"]).widths);
    const total = lead.total + lead.gap + cell * year.length;
    const scale = 304 / (total * SQUEEZE * 1.06);
    // In units of the card, for a font of 100 pixels
    const units = SQUEEZE * scale;
    layouts.set(key, {
      parts,
      year,
      scale,
      cell: cell * units,
      left: 160 - (total * units) / 2,
      leadWidth: lead.total * units,
      start: (lead.total + lead.gap) * units,
    });
  }
  return layouts.get(key);
}

// The words on one line, that end with a year: it shows the year before, then each of its digits spins like a reel
// and stops on the new one, from the first to the last. `t` counts the seconds since the card came up.
export function roulette(s, text, y, t) {
  const { parts, year, cell, scale, left, leadWidth, start } = layout(text);
  const before = String(Number(year) - 1).padStart(year.length, "0");
  const ctx = s.front.ctx;
  const place = (canvas, center, middle) => {
    const [width, height] = [canvas.width / s.unit, canvas.height / s.unit];
    ctx.drawImage(canvas, center - width / 2, middle - height / 2, width, height);
  };

  place(once(s, `${text}|lead`, () => print(parts, scale * s.unit)), left + leadWidth / 2, y);

  ctx.save();
  ctx.beginPath();
  ctx.rect(left + start - cell, y - (WINDOW * scale) / 2, cell * (year.length + 2), WINDOW * scale);
  ctx.clip();
  [...year].forEach((digit, i) => {
    const from = Number(before[i]);
    // Two full turns for the first reel, one more for each of the next
    const turns = 10 * (i + 2) + ((Number(digit) - from + 10) % 10);
    const progress = Math.min(1, Math.max(0, (t - HOLD) / (SPIN + i * NEXT_REEL)));
    const position = from + turns * (1 - (1 - progress) ** 3);

    for (const shown of [Math.floor(position), Math.floor(position) + 1]) {
      const drop = (position - shown) * PITCH * scale;
      if (Math.abs(drop) >= PITCH * scale) continue;
      const canvas = once(s, `${text}|digit|${shown % 10}`, () => print([String(shown % 10)], scale * s.unit, parts.length, 10 * scale * s.unit));
      // The reels lean like the type
      place(canvas, left + start + (i + 0.5) * cell + SLANT * drop, y + drop);
    }
  });
  ctx.restore();
  hairs(s);
}

// The same words one under the other, from the left edge `x`, as large as `width` and the card allow
export function stacked(s, text, x, width) {
  const parts = inked(text);
  const widest = Math.max(...parts.map((part) => measure([part]).total)) * SQUEEZE * 1.06;
  // Units of the card for a font of 100 pixels
  const scale = Math.min(width / widest, (s.h * 0.8) / (parts.length * 90));
  const line = 90 * scale;

  parts.forEach((part, i) => {
    const canvas = once(s, `${text}|${i}|${width}`, () => print([part], scale * s.unit, i));
    const y = s.h / 2 + (i - (parts.length - 1) / 2) * line;
    s.front.ctx.drawImage(canvas, x, y - canvas.height / s.unit / 2, canvas.width / s.unit, canvas.height / s.unit);
  });
  hairs(s);
}
