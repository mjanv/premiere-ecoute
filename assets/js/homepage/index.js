import { Player } from "../wrapped/player";
import { Covers } from "../wrapped/renders/pixel/covers";
import { Screen } from "../wrapped/renders/pixel/screen";
import { loudFont } from "../wrapped/renders/pixel/streamer/loud";
import { FEATURES } from "./features";
import { Stage } from "./stage";

// The public home page, drawn with the kit of the pixel Wrapped: the first screen, then a picture for each
// feature under it. The page keeps its text and links in HTML. A click on a cover of the wall plays the previews of its
// album.

const FRAME_MS = 1000 / 30;
// The pictures of the features move like a flipbook
const FLIP_MS = 1000 / 15;
// With reduced motion a picture is shown as it is at this moment, and stays so
const SETTLED_S = 6;

export const Homepage = {
  mounted() {
    const still = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    const covers = new Covers();
    const albums = JSON.parse(this.el.dataset.albums);
    const urls = albums.map((album) => album.cover_url);
    urls.forEach((url) => covers.load(url));

    const stage = new Stage(this.el, covers, albums, still);
    this.player = new Player(this);
    this.listenTo(stage);
    const blank = document.createElement("canvas");
    const features = [...this.el.querySelectorAll("[data-feature]")].map((canvas) => {
      const screen = new Screen(canvas, { cols: 52, rows: 52 });
      const draw = (t) => {
        screen.begin();
        // Without the worn paper of a poster: its marks would draw the edges of the picture on the page
        screen.papers.dark ||= blank;
        FEATURES[canvas.dataset.feature](screen, still ? SETTLED_S : t, covers, urls);
        screen.compose();
      };
      return { canvas, draw, every: FLIP_MS };
    });
    this.parts = [
      { canvas: stage.canvas, draw: (t) => stage.draw(t), every: FRAME_MS },
      ...features,
    ];

    // What is out of the window is not drawn, but for once ahead: it is there when the page scrolls to it
    this.parts.forEach((part) => (part.last = -Infinity));
    this.observer = new IntersectionObserver((entries) =>
      entries.forEach(({ target, isIntersecting }) => (this.parts.find(({ canvas }) => canvas === target).visible = isIntersecting)),
    );
    this.parts.forEach(({ canvas }) => this.observer.observe(canvas));

    loudFont().then(() => {
      if (this.gone) return;
      this.from = performance.now();
      this.tick(this.from);
    });
  },

  listenTo(stage) {
    const wall = this.el.querySelector("[data-slot=wall]");
    wall.addEventListener("click", (event) => {
      const hit = stage.hit(event);
      if (!hit) return;
      this.player.listen(hit.album.id);
      stage.clicked = hit;
    });
    wall.addEventListener("mousemove", (event) => (wall.style.cursor = stage.hit(event) ? "pointer" : ""));
    stage.isPlaying = (album) => this.player.playing === album.id;
  },

  tick(now) {
    this.frame = requestAnimationFrame((next) => this.tick(next));
    for (const part of this.parts) {
      // A frame is due a little early rather than one refresh late
      if (!(part.visible || part.last === -Infinity) || now - part.last < part.every - 4) continue;
      part.last = now;
      part.draw((now - this.from) / 1000);
    }
  },

  destroyed() {
    this.gone = true;
    cancelAnimationFrame(this.frame);
    this.observer.disconnect();
    this.player.destroy();
  },
};
