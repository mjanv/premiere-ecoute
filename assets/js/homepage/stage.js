import { PALETTES, clamp, cover, hash, skyline } from "../wrapped/renders/pixel/kit";
import { Screen, bayer, mix } from "../wrapped/renders/pixel/screen";
import { rehearse, shout } from "../wrapped/renders/pixel/streamer/loud";
import { sky } from "../wrapped/renders/pixel/streamer/sky";

// The first screen of the home page: the night sky, a wall of covers, a ridge in front of it, and the title.
// What has a place in the page is drawn at the place of the element that carries its `data-slot`.

const NIGHT = PALETTES.plum.bg;
const night = (color, k) => mix(NIGHT, color, k);
const RIDGE = { bg: NIGHT, dim: NIGHT, a: night(PALETTES.plum.a, 0.95), b: night(PALETTES.plum.b, 0.85), hot: night(PALETTES.plum.hot, 0.85) };
// Dots of the ridge in one unit of the grid
const FINE = 2;
// The side of a cover of the wall and the space between two, in units of the grid
const COVER = 38;
const GAP = 5;
// The frame of the cover being played
const PAPER = [255, 240, 251];
// How often a cover turns over
const TURN_S = 12;
// What a frame may spend printing the title ahead
const PRINTING_MS = 5;
// When each line of the title lands
const LANDS = [0.1, 0.35];
const LANDING_S = 0.22;
// The empty edge around a line of the title as it is printed
const MARGIN = 4;
// Width of the title for a height of 1, and the middle of its lines
const TITLE_RATIO = 1.62;
const LINES_AT = [0.2, 0.72];
// The ink of each line, the one of the other printed underneath: the pink and the lilac of the application,
// brighter since the print wears them
const INKS = ["#ff4a9e", "#c3a1ff"];

// The screen seen through a mask: a pixel shows when `seen` lets it
const through = (s, seen) => {
  const view = Object.create(s);
  view.px = (x, y, color) => {
    if (seen(x | 0, y | 0)) s.px(x, y, color);
  };
  return view;
};

export class Stage {
  constructor(el, covers, albums, still) {
    this.canvas = el.querySelector("[data-stage]");
    this.covers = covers;
    this.albums = albums;
    // The covers of the wall as they were last drawn, and the one clicked last
    this.hits = [];
    this.clicked = null;
    this.isPlaying = () => false;
    this.still = still;
    this.slots = Object.fromEntries([...el.querySelectorAll("[data-slot]")].map((slot) => [slot.dataset.slot, slot]));
    this.lines = this.slots.title.textContent.trim().split(/\s+/);
    this.landed = null;
    this.dots = document.createElement("canvas");
  }

  // The place of an element of the page, in units of the grid
  place(element) {
    const box = element.getBoundingClientRect();
    const scale = this.s.cols / this.origin.width;
    return { x: (box.left - this.origin.left) * scale, y: (box.top - this.origin.top) * scale, w: box.width * scale, h: box.height * scale };
  }

  screen() {
    const width = this.canvas.parentElement.clientWidth;
    this.narrow = width < 768;
    // As many whole pixels as the width holds: scaled by a fraction, they would not all be the same size
    const device = width * Math.min(window.devicePixelRatio || 1, 2);
    const cols = Math.round(device / Math.max(2, Math.round(device / (this.narrow ? 150 : 360))));
    this.s ||= new Screen(this.canvas, { cols, rows: 60 });
    this.s.base = cols;
    return this.s;
  }

  draw(t) {
    const s = this.screen();
    s.begin();
    this.origin = this.canvas.getBoundingClientRect();

    s.back.fill(NIGHT);
    // Stars that stay still, as at this moment
    sky(s, 0, { low: PALETTES.plum.b, high: PALETTES.plum.hot, shooting: false });
    // No star behind what is to be read
    const { x, y, w, h } = this.place(this.slots.pitch);
    s.back.rect(x - 1, y, w + 2, h, NIGHT);

    this.wall(s, t);
    this.ridge(s, this.still ? 0 : t);
    this.title(s, t);
    s.compose();
  }

  // The cover of the wall under the pointer, if any
  hit({ clientX, clientY }) {
    const box = this.canvas.getBoundingClientRect();
    const x = ((clientX - box.left) * this.s.cols) / box.width;
    const y = ((clientY - box.top) * this.s.cols) / box.width;
    return this.hits.find((hit) => x >= hit.x && x < hit.x + COVER && y >= hit.y && y < hit.y + COVER);
  }

  // Covers side by side to the edge of the page, that turn over one after the other. The one being played is framed and
  // stays as it is
  wall(s, t) {
    const place = this.place(this.slots.wall);
    const box = { x: Math.round(place.x), y: Math.round(place.y), w: Math.ceil(place.w), h: Math.ceil(place.h) };
    // Beside the text it comes out of the night, from the left
    const edge = this.narrow ? 0 : box.w * 0.35;
    const view = through(s, (x, y) => y >= box.y && x >= box.x && (!edge || bayer(x, y) < (x - box.x) / edge));
    const cell = COVER + GAP;
    this.hits = [];

    for (let row = 0; row * cell < box.h; row++) {
      for (let column = -1; column * cell < box.w; column++) {
        const index = column + 1 + row * 5;
        const album = this.albums[index % Math.max(1, this.albums.length)];
        const playing = album && this.isPlaying(album) && this.clicked?.row === row && this.clicked.column === column;
        const turned = (t + hash(row, column) * TURN_S) % TURN_S;
        const res = this.still || playing || turned > 0.9 ? COVER : turned < 0.3 || turned > 0.6 ? 8 : 4;
        const x = Math.round(box.x + column * cell + (row % 2 ? cell / 2 : 0));
        const y = box.y + row * cell;
        cover(view, this.covers, album?.cover_url, x, y, COVER, { res, pal: PALETTES.plum });
        if (album) this.hits.push({ album, row, column, x, y });
        if (playing) this.frame(view, x, y);
      }
    }
  }

  // In the space around a cover
  frame(s, x, y) {
    const [from, side] = [2, COVER + 4];
    s.rect(x - from, y - from, side, 1, PAPER);
    s.rect(x - from, y + COVER + 1, side, 1, PAPER);
    s.rect(x - from, y - from, 1, side, PAPER);
    s.rect(x + COVER + 1, y - from, 1, side, PAPER);
  }

  // Along the foot of the screen, in dots half the size of the others and unevenly inked. Its own sky is left out:
  // the covers show there
  ridge(s, t) {
    const [w, h] = [s.cols * FINE, Math.round(Math.min(s.h * 0.11, 17)) * FINE];
    if (this.dots.width !== w || this.dots.height !== h) [this.dots.width, this.dots.height] = [w, h];
    const ctx = this.dots.getContext("2d");
    const image = ctx.createImageData(w, h);
    const px = (x, y, color) => {
      // The beams that rise above it, which alone are drawn in this very colour, are left out too
      if (color === RIDGE.a || color.every((v, i) => v === NIGHT[i])) return;
      const ink = 0.8 + 0.2 * hash(x, y, 3);
      const [r, g, b] = color.map((v) => v * ink);
      image.data.set([r, g, b, 255], (y * w + x) * 4);
    };
    skyline({ px }, 0, 0, w, h, t, 0.4, RIDGE, 0, false);
    ctx.putImageData(image, 0, 0);

    s.front.ctx.imageSmoothingEnabled = false;
    s.front.ctx.drawImage(this.dots, 0, s.h - h / FINE, s.cols, h / FINE);
    s.front.ctx.imageSmoothingEnabled = true;
  }

  title(s, t) {
    const slot = this.place(this.slots.title);
    const w = Math.round(Math.min(slot.w, slot.h * TITLE_RATIO));
    const h = w / TITLE_RATIO;
    const top = slot.y + (slot.h - h) / 2;
    const line = (stage, i, scale = 1, alpha = 1) =>
      shout(stage, this.lines[i], { x: slot.x + w / 2, y: top + h * LINES_AT[i], width: w + 2 * MARGIN, height: 400, scale, alpha, ink: i, colors: INKS });

    // Printed ahead, a little at each frame: it would hold the page otherwise
    const size = `${s.unit}|${w}`;
    if (size !== this.printedFor) {
      this.printedFor = size;
      this.printing = rehearse(s, (stage) => this.lines.forEach((_, i) => line(stage, i)), [0]);
    }
    const until = performance.now() + PRINTING_MS;
    while (this.printing && performance.now() < until) if (this.printing.next().done) this.printing = null;
    if (this.printing) return;

    this.landed ??= t;
    this.lines.forEach((_, i) => {
      const since = this.still ? 1 : (t - this.landed - LANDS[i]) / LANDING_S;
      if (since > 0) line(s, i, 1 + 0.5 * (1 - clamp(since)) ** 2, clamp(since * 2));
    });
  }
}
