// A QR code drawn with the pixels of the card: dark modules on a white plate, so that a phone can read it off
// the stream.

import qrcode from "qrcode-generator";

// Units of the grid for one module of the code, and modules of white around it
const MODULE = 3;
const QUIET = 3;
const WHITE = [255, 255, 255];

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

// The code of `text`, centred on (x, y), in the `ink` of the card. Returns the top and the side of the plate.
export function qr(s, text, x, y, ink) {
  const made = code(text);
  const count = made.getModuleCount();
  const side = (count + 2 * QUIET) * MODULE;
  const left = Math.round(x - side / 2);
  const top = Math.round(y - side / 2);

  s.rect(left, top, side, side, WHITE);
  for (let row = 0; row < count; row++) {
    for (let column = 0; column < count; column++) {
      if (made.isDark(row, column)) s.rect(left + (column + QUIET) * MODULE, top + (row + QUIET) * MODULE, MODULE, MODULE, ink);
    }
  }
  return { top, side };
}
