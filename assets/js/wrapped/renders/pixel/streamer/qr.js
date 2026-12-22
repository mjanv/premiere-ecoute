// A QR code printed like the type of the card: dark modules on a plate of its palest ink, tinted towards the bottom,
// with a second ink off register underneath. The plate stays far lighter than the modules, so that a phone can read it
// off the stream.

import qrcode from "qrcode-generator";
import { mix } from "../screen";

// Units of the grid for one module of the code, and modules of white around it
const MODULE = 3;
const QUIET = 3;
// The second ink, how far it shows, and the deep one of the three eyes
const SECOND = [163, 24, 143];
const OFF = 2;
const EYE = [140, 12, 96];
// Shades of the plate from top to bottom
const SHADES = 6;
// Steps of the rounded corners, from the edge
const CORNER = [4, 2, 1, 1];

// The modules of each text, made once
const codes = new Map();
const code = (text) => {
  if (!codes.has(text)) {
    const made = qrcode(0, "M");
    made.addData(text);
    made.make();
    codes.set(text, made);
  }
  return codes.get(text);
};

function plate(s, left, top, side, fill) {
  for (let j = 0; j < side; j++) {
    const cut = CORNER[Math.min(j, side - 1 - j)] || 0;
    fill(left + cut, top + j, side - 2 * cut, j / side);
  }
}

// The code of `text`, centred on (x, y), in the palette of the card. Returns the top and the side of the plate.
export function qr(s, text, x, y, pal) {
  const made = code(text);
  const count = made.getModuleCount();
  const side = (count + 2 * QUIET) * MODULE;
  const left = Math.round(x - side / 2);
  const top = Math.round(y - side / 2);

  const tint = mix(pal.hot, SECOND, 0.28);
  plate(s, left + OFF, top + OFF, side, (px, py, w) => s.rect(px, py, w, 1, SECOND));
  // Dithered from one shade to the next only: dots of the two ends would pass for modules on a large screen
  const shade = (i) => mix(pal.hot, tint, i / SHADES);
  plate(s, left, top, side, (px, py, w, down) => {
    const i = Math.floor(down * SHADES);
    s.dither(px, py, w, 1, shade(i), shade(i + 1), down * SHADES - i);
  });

  // The centre of an eye: three modules by three, two modules from the edges
  const eye = (i) => (i >= 2 && i <= 4 ? 1 : i >= count - 5 && i <= count - 3 ? 2 : 0);
  for (let row = 0; row < count; row++) {
    for (let column = 0; column < count; column++) {
      if (!made.isDark(row, column)) continue;
      const eyed = eye(row) && eye(column) && eye(row) + eye(column) < 4;
      s.rect(left + (column + QUIET) * MODULE, top + (row + QUIET) * MODULE, MODULE, MODULE, eyed ? EYE : pal.bg);
    }
  }
  return { top, side };
}
