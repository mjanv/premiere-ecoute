// Many covers on one picture, side by side in rows of `columns`: a page that shows them all loads one file. Drawn as
// pixels, or as they are when the covers are asked sharp.

// Cells per side of a cover drawn as pixels: more of them for a larger one, from its size in units
const cells = (size) => (size < 4 ? 4 : size < 9 ? 8 : size < 16 ? 16 : 24);

export class Sprite {
  constructor({ url, tile, columns }) {
    this.tile = tile;
    this.columns = columns;
    this.mosaics = new Map();
    const image = new Image();
    image.onload = () => (this.image = image);
    image.src = url;
  }

  // The whole picture with `res` pixels per cover, made once
  mosaic(res) {
    if (!this.mosaics.has(res)) {
      const canvas = document.createElement("canvas");
      canvas.width = this.columns * res;
      canvas.height = (this.image.height / this.tile) * res;
      const ctx = canvas.getContext("2d");
      ctx.imageSmoothingQuality = "high";
      ctx.drawImage(this.image, 0, 0, canvas.width, canvas.height);
      this.mosaics.set(res, canvas);
    }
    return this.mosaics.get(res);
  }

  // Draws one cover on the layer of the type, over the pixels. `size` is its side, in units, possibly not whole
  draw(s, index, x, y, size, sharp) {
    if (!this.image) return;
    const res = sharp ? this.tile : cells(size);
    const { ctx } = s.front;
    ctx.imageSmoothingEnabled = sharp;
    ctx.drawImage(sharp ? this.image : this.mosaic(res), (index % this.columns) * res, Math.floor(index / this.columns) * res, res, res, x, y, size, size);
  }
}
