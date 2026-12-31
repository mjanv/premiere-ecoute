import * as draw from "../pixel/draw";

// The pictures already loaded, so that a card drawn again does not wait
const images = new Map();

function load(url) {
  if (!images.has(url)) {
    images.set(
      url,
      new Promise((resolve) => {
        const image = new Image();
        image.onload = () => resolve(image);
        // Tried again the next time the card is drawn
        image.onerror = () => {
          images.delete(url);
          resolve(null);
        };
        image.src = url;
      }),
    );
  }
  return images.get(url);
}

// What each canvas shows, to only draw again what changed: LiveView calls `updated` for the whole page
const drawn = new WeakMap();

async function drawCanvas(canvas) {
  const { draw: kind, src } = canvas.dataset;
  const image = src && (await load(src));
  // The canvas may have gone, or been given another picture, in the meantime
  if (!canvas.isConnected || src !== canvas.dataset.src) return;

  // What is under the canvas stays visible
  if (src && !image && canvas.dataset.waves === "false") return;

  const box = { width: canvas.parentElement.clientWidth, height: canvas.parentElement.clientHeight };
  if (!box.width || !box.height) return;
  const style = getComputedStyle(canvas);
  const [ink, ground, unlit] = ["--ink", "--ground", "--unlit"].map((name) => style.getPropertyValue(name).trim());

  const drawing = JSON.stringify([box, ink, ground, unlit, canvas.dataset, Boolean(image)]);
  if (drawn.get(canvas) === drawing) return;
  drawn.set(canvas, drawing);

  const name = ["picture", "colors"].includes(kind) && !image ? "waves" : kind;
  draw[name](canvas, box, { ink, ground, unlit }, canvas.dataset, image);
}

// Draws the cards of the page as soon as it is there: the hooks only start once the socket is connected
export function drawPixelCanvases() {
  document.querySelectorAll('canvas[phx-hook="PixelCanvas"]').forEach(drawCanvas);
}

// Draws a piece of a pixel card, named by `data-draw`, and draws it again when its data or the size of its box change.
// The colours are the `--ink`, `--ground` and `--unlit` variables of the canvas.
export const PixelCanvas = {
  mounted() {
    this.observer = new ResizeObserver(() => drawCanvas(this.el));
    this.observer.observe(this.el.parentElement);
  },

  updated() {
    drawCanvas(this.el);
  },

  destroyed() {
    this.observer.disconnect();
  },
};
