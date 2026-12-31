import { GLYPHS, clean } from "../wrapped/renders/pixel/font";
import { bayer, hex } from "../wrapped/renders/pixel/screen";

// Drawings of the pixel cards, on canvases that fill the element they are in. Each one gets the canvas, the size of that
// element in CSS pixels, its two colours and the data attributes of the canvas.

// Space left on each side of a lamp title, in lamps
const TITLE_SIDE = 4;
// How many of the lamps of the ball are lit before it takes smaller ones
const BALL_FULL = 0.9;

// The cells of a text, and its width: a narrow dot, and a zero without its stroke, which reads better this large
function cells(text) {
  const lit = [];
  let x = 0;
  for (const char of clean(text)) {
    if (char === ".") x -= 1;
    const rows = char === " " ? null : char === "0" ? GLYPHS.O : GLYPHS[char] || GLYPHS["\0"];
    rows?.forEach((row, j) => [...row].forEach((dot, i) => dot === "#" && lit.push([x + i, j])));
    x += char === " " || char === "." ? 4 : 6;
  }
  return { lit, width: x - 1 };
}

// Gives a canvas the size of its box, in the pixels of the screen
function fit(canvas, width, height) {
  const ratio = window.devicePixelRatio || 1;
  canvas.width = Math.round(width * ratio);
  canvas.height = Math.round(height * ratio);
  canvas.style.width = `${width}px`;
  canvas.style.height = `${height}px`;
  const ctx = canvas.getContext("2d");
  ctx.scale(ratio, ratio);
  return ctx;
}

function lamp(ctx, x, y, radius) {
  ctx.beginPath();
  ctx.arc(x, y, radius, 0, Math.PI * 2);
  ctx.fill();
}

// A board of lamps that spells a text. `off` is the size of those that are off, `edge` how many are left out on each side.
function board(canvas, { width, height }, { ink, unlit }, { text, cell }, { off, edge }) {
  const { lit, width: length } = cells(text);
  const size = Math.min(Number(cell), width / (length + 2 * TITLE_SIDE));
  const cols = Math.floor(width / size);
  const rows = Math.floor(height / size);
  const top = Math.floor((rows - 7) / 2);
  const on = new Set(lit.map(([x, y]) => `${x + TITLE_SIDE},${y + top}`));
  const ctx = fit(canvas, width, height);
  const middle = (height - rows * size) / 2;

  for (let y = edge; y < rows - edge; y++) {
    for (let x = edge; x < cols - edge; x++) {
      const isOn = on.has(`${x},${y}`);
      ctx.fillStyle = isOn ? ink : unlit;
      lamp(ctx, (x + 0.5) * size, middle + (y + 0.5) * size, size * (isOn ? 0.45 : off));
    }
  }
}

// The title of a card. The lamps get smaller when it is too long.
export function title(canvas, box, colors, data) {
  board(canvas, box, colors, data, { off: 0.2, edge: 0 });
}

// The title of a page: a plate with holes, as the one of a speaker, lit where the title is
export function plate(canvas, box, colors, data) {
  board(canvas, box, colors, data, { off: 0.27, edge: 1 });
}

// A text in square pixels, for the scores and counts. The canvas takes the size of the text.
export function text(canvas, _box, { ink }, { text, cell }) {
  const { lit, width } = cells(text);
  const size = Number(cell);
  const ctx = fit(canvas, width * size, 7 * size);
  ctx.fillStyle = ink;
  lit.forEach(([x, y]) => ctx.fillRect(x * size, y * size, size, size));
}

// A ball of lamps, one lit for each session. It is 11 lamps wide, which about 100 sessions fill, then grows taller. The
// lamps only shrink once the card is nearly full.
export function ball(canvas, { width, height }, { ink, unlit }, { count }) {
  const total = Number(count);
  const margin = 8;
  let cols = 11;
  let rows;
  let size;
  for (;; cols += 2) {
    size = (width - margin) / cols;
    rows = Math.floor((height - margin) / size);
    if (rows % 2 === 0) rows--;
    if (cols * rows * BALL_FULL >= total || size < 2) break;
  }

  const lamps = [];
  for (let y = 0; y < rows; y++) {
    for (let x = 0; x < cols; x++) {
      const distance = Math.hypot(x - (cols - 1) / 2, y - (rows - 1) / 2);
      lamps.push([distance + bayer(x, y) * 0.55, x, y]);
    }
  }

  const ctx = fit(canvas, width, height);
  const left = (width - cols * size) / 2;
  const top = (height - rows * size) / 2;
  lamps
    .sort((a, b) => a[0] - b[0])
    .forEach(([, x, y], index) => {
      ctx.fillStyle = index < total ? ink : unlit;
      lamp(ctx, left + (x + 0.5) * size, top + (y + 0.5) * size, size * (index < total ? 0.43 : 0.19));
    });
}

// Fills the canvas with square dots of `dot` CSS pixels. `paint(width, height)`, their number, gives the colour at x and y.
function dots(canvas, box, dot, paint) {
  const width = Math.ceil(box.width / dot);
  const height = Math.ceil(box.height / dot);
  canvas.width = width;
  canvas.height = height;
  canvas.style.width = `${width * dot}px`;
  canvas.style.height = `${height * dot}px`;
  const ctx = canvas.getContext("2d");
  const image = ctx.createImageData(width, height);
  const color = paint(width, height);
  for (let i = 0; i < width * height; i++) image.data.set([...color(i % width, Math.floor(i / width)), 255], i * 4);
  ctx.putImageData(image, 0, 0);
}

// Fills the canvas with two inks: the light one where `level(x, y)`, between 0 and 1, is over the dither
function dither(canvas, box, { ground, ink }, dot, level) {
  const [dark, light] = [hex(ground), hex(ink)];
  dots(canvas, box, dot, (width, height) => {
    const levels = level(width, height);
    return (x, y) => (bayer(x, y) < levels(x, y) ? light : dark);
  });
}

// The pixels of a picture, cropped to fill this size
function crop(image, width, height) {
  const copy = document.createElement("canvas");
  copy.width = width;
  copy.height = height;
  const ctx = copy.getContext("2d", { willReadFrequently: true });
  const scale = Math.max(width / image.width, height / image.height);
  const [w, h] = [image.width * scale, image.height * scale];
  ctx.drawImage(image, (width - w) / 2, (height - h) / 2, w, h);
  return ctx.getImageData(0, 0, width, height).data;
}

const distance = (a, b) => (a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2;
const nearest = (colors, c) => colors.reduce((best, color) => (distance(color, c) < distance(best, c) ? color : best));
const average = (colors) => [0, 1, 2].map((k) => colors.reduce((sum, c) => sum + c[k], 0) / colors.length);

// The colours a picture is made of. They start as far from each other as they can, so that a small bright touch counts, then each
// one moves to the middle of those it stands for (k-means).
function scheme(image, count) {
  const data = crop(image, 32, 32);
  const cells = [];
  for (let i = 0; i < data.length; i += 4) cells.push([data[i], data[i + 1], data[i + 2]]);

  let colors = [nearest(cells, average(cells))];
  while (colors.length < count) {
    const apart = cells.map((c) => distance(c, nearest(colors, c)));
    colors.push(cells[apart.indexOf(Math.max(...apart))]);
  }
  for (let turn = 0; turn < 6; turn++) {
    const groups = new Map(colors.map((color) => [color, []]));
    cells.forEach((c) => groups.get(nearest(colors, c)).push(c));
    colors = [...groups].map(([color, group]) => (group.length ? average(group) : color));
  }
  return colors;
}

// Waves that leave a point, where there is no picture to show
export function waves(canvas, box, colors, { dot }) {
  dither(canvas, box, colors, Number(dot), (width, height) => {
    const reach = Math.hypot(width, height) * 0.75;
    return (x, y) => {
      const distance = Math.hypot(x - width / 2, y - height / 2);
      if (distance < 5) return 1;
      return (0.5 + 0.5 * Math.cos(distance / 3.4)) * Math.max(0, 1.05 - distance / reach);
    };
  });
}

// A picture in two inks, cropped to fill the canvas, its contrast stretched to the darkest and lightest of its greys
export function picture(canvas, box, colors, { dot }, image) {
  dither(canvas, box, colors, Number(dot), (width, height) => {
    const data = crop(image, width, height);
    const greys = new Float32Array(width * height);
    for (let i = 0; i < greys.length; i++) greys[i] = 0.3 * data[i * 4] + 0.59 * data[i * 4 + 1] + 0.11 * data[i * 4 + 2];
    const sorted = Float32Array.from(greys).sort();
    const low = sorted[Math.floor(sorted.length * 0.04)];
    const range = sorted[Math.floor(sorted.length * 0.96)] - low || 1;
    return (x, y) => (greys[y * width + x] - low) / range;
  });
}

// A picture in the few colours it is made of, cropped to fill the canvas. The dither mixes them for the shades in between.
export function colors(canvas, box, _colors, { dot }, image) {
  const inks = scheme(image, 6);
  dots(canvas, box, Number(dot), (width, height) => {
    const data = crop(image, width, height);
    return (x, y) => {
      const i = (y * width + x) * 4;
      const shift = (bayer(x, y) - 0.5) * 90;
      return nearest(inks, [data[i] + shift, data[i + 1] + shift, data[i + 2] + shift]);
    };
  });
}
