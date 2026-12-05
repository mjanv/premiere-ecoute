import { Covers } from "../covers";
import { fonts } from "../poster";
import { Screen } from "../screen";
import { COLS, ROWS, scene } from "./cards";

// Wrapped of a streamer: wide pixel cards gone through one after the other, drawn on one canvas with the
// kit of the pixel render. The server sends the cards as data; this hook runs the playback (navigation,
// auto-advance, the dissolve between cards) and asks the scene of the current card for a frame.

const DISSOLVE_MS = 480;
// With reduced motion every card is shown as it ends, and nothing moves
const SETTLED_S = 60;

// Every picture the cards mention, however deep
const coverUrls = (value) =>
  typeof value === "string"
    ? []
    : value && typeof value === "object"
      ? Object.entries(value).flatMap(([key, item]) =>
          key === "cover_url" && item ? [item] : Array.isArray(item) ? item.flatMap((one) => (typeof one === "string" ? [one] : coverUrls(one))) : coverUrls(item),
        )
      : [];

export const WrappedStreamer = {
  mounted() {
    const el = this.el;
    this.cards = JSON.parse(el.dataset.cards);
    // The rank of a card among the cards of its type, so that two quarters do not look the same
    const seen = {};
    this.cards.forEach((card) => (card.slot = seen[card.type] = (seen[card.type] ?? -1) + 1));

    this.context = {
      year: Number(el.dataset.year),
      streamer: this.cards[0]?.streamer,
      labels: JSON.parse(el.dataset.labels),
      covers: new Covers(),
    };
    coverUrls(this.cards).forEach((url) => this.context.covers.load(url));

    this.screen = new Screen(el.querySelector("[data-screen]"), { cols: COLS, rows: ROWS, grow: true });
    fonts();
    this.reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    // Off, the progress bar still fills but the viewer moves to the next card
    this.autoplay = el.dataset.autoplay !== "false";
    this.index = 0;
    this.elapsed = 0;

    el.querySelectorAll("[data-step]").forEach((button) => button.addEventListener("click", () => this.go(Number(button.dataset.step))));
    this.onKey = (event) => {
      if (event.key === "ArrowRight") this.go(1);
      else if (event.key === "ArrowLeft") this.go(-1);
    };
    window.addEventListener("keydown", this.onKey);

    this.frame = (now) => {
      this.raf = requestAnimationFrame(this.frame);
      const delta = Math.min(now - (this.last || now), 100);
      this.last = now;
      if (document.hidden) return;

      if (!this.reduced) {
        this.elapsed += delta;
        const length = scene(this.cards[this.index]).duration * 1000;
        if (this.autoplay && this.elapsed >= length && this.index < this.cards.length - 1) this.show(this.index + 1);
      }
      this.draw(now);
    };
    this.show(0);
    this.raf = requestAnimationFrame(this.frame);
  },

  destroyed() {
    cancelAnimationFrame(this.raf);
    window.removeEventListener("keydown", this.onKey);
  },

  go(step) {
    const next = Math.min(this.cards.length - 1, Math.max(0, this.index + step));
    if (next !== this.index) this.show(next);
  },

  show(index) {
    // The outgoing frame dissolves into the new card
    if (this.screen.h) this.screen.snapshot();
    this.changed = performance.now();
    this.index = index;
    this.elapsed = 0;

    const count = this.cards.length;
    this.el.querySelector("[data-page]").textContent = `${String(index + 1).padStart(2, "0")} / ${String(count).padStart(2, "0")}`;
    this.el.querySelectorAll("[data-step]").forEach((button) => {
      const step = Number(button.dataset.step);
      button.disabled = (step < 0 && index === 0) || (step > 0 && index === count - 1);
    });
  },

  draw(now) {
    const s = this.screen;
    const card = this.cards[this.index];
    const current = scene(card);
    const t = this.reduced ? SETTLED_S : this.elapsed / 1000;

    s.begin();
    current.draw(s, card, t, this.context);
    this.foot(s);
    s.compose();

    if (!this.reduced) s.dissolve((now - this.changed) / DISSOLVE_MS);
    this.progress(s, current);
  },

  // Where the card comes from, in the margin at the bottom; the controls between the arrows say which one it is
  foot(s) {
    const style = { size: 3.6, mono: true, color: s.ink, alpha: 0.6, spacing: 0.2 };
    // The frame of the card is centred in a wider window: the foot keeps to the edge
    s.front.type(`WRAPPED ${this.context.year} · ${(this.context.streamer || "").toUpperCase()}`, 10 - s.ox, s.h - 10, style);
  },

  // One segment per card along the top of the window (drawn after the frame: in pixels of the whole grid)
  progress(s, current) {
    const count = this.cards.length;
    const gap = 1.5;
    const width = (s.cols - 20 - (count - 1) * gap) / count;
    const done = this.reduced ? 1 : Math.min(1, this.elapsed / (current.duration * 1000));

    for (let i = 0; i < count; i++) {
      const x = 10 + i * (width + gap);
      s.back.rect(x, 4, width, 1, s.ink, 0.28);
      if (i <= this.index) s.back.rect(x, 4, i < this.index ? width : width * done, 1, s.ink);
    }
  },
};
