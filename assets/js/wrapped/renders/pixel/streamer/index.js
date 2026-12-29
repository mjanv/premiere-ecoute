import { Player } from "../../../player";
import { analyser, unlock } from "../../../sound";
import { seen } from "../../../usage";
import { Covers } from "../covers";
import { fonts } from "../poster";
import { Screen } from "../screen";
import { Blocks } from "./blocks";
import { ANNOUNCE, COLS, ROWS, scene, tinted } from "./cards";
import { PALETTES } from "../kit";
import { loudFont } from "./loud";
import { Ribbons } from "./ribbons";
import { Spectrum } from "./spectrum";
import { Sprite } from "./sprite";

// Wrapped of a streamer: wide pixel cards gone through one after the other, drawn on one canvas with the
// kit of the pixel render. The server sends the cards as data; this hook runs the playback (navigation,
// auto-advance, the dissolve between cards) and asks the scene of the current card for a frame. A click on
// an album cover plays the previews of its best tracks, on a single or a track title that one, until it is clicked again, stopped or the card changes.
// While they play, a player at the bottom names the track, skips to the one before or after, or stops, and the
// spectrum of the music rises behind the card, under its covers and type, in the colours of the album.

const DISSOLVE_MS = 480;
// How long a card waits for its song before it goes on without it
const SONG_WAIT_MS = 12000;
// What a frame may spend printing the type of the closing card ahead
const REHEARSAL_MS = 4;
// The spectrum of the music: how far up the card it reaches, and how faint it is
const SPECTRUM_HEIGHT = 0.45;
const SPECTRUM_ALPHA = 0.4;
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

// The cover of everything the cards can play, by its key: the tracks of a run take their album's
const playCovers = (value, found = new Map()) => {
  if (value && typeof value === "object") {
    if (value.play && value.cover_url) {
      found.set(value.play, value.cover_url);
      value.tracks?.forEach((track) => found.set(track.play, value.cover_url));
    }
    Object.values(value).forEach((item) => playCovers(item, found));
  }
  return found;
};

// The card asked for in the address, by its page number or as the last one, if any
const opening = (count) => {
  const asked = new URLSearchParams(window.location.search).get("card");
  const index = asked === "last" ? count - 1 : /^\d+$/.test(asked || "") ? Math.min(Number(asked), count - 1) : 0;
  return index > 0 ? index : null;
};

export const WrappedStreamer = {
  mounted() {
    const el = this.el;
    this.cards = JSON.parse(el.dataset.cards);
    // The rank of a card among the cards of its type, so that two months do not look the same
    const seen = {};
    this.cards.forEach((card) => (card.slot = seen[card.type] = (seen[card.type] ?? -1) + 1));

    this.context = {
      year: Number(el.dataset.year),
      streamer: this.cards[0]?.streamer,
      labels: JSON.parse(el.dataset.labels),
      locale: el.dataset.locale,
      covers: new Covers(),
      ribbons: new Ribbons(),
      // Where what can be listened to is on the frame being drawn, in its units
      clickable: (key, x, y, w, h = w) => key && this.hits.push({ key, x, y, w, h }),
      // And where an address is, that a click opens
      link: (url, x, y, w, h) => this.hits.push({ url, x, y, w, h }),
      // And where a button of the card is, that a click runs; without `run`, a click there does nothing
      button: (run, x, y, w, h) => this.hits.push({ run, x, y, w, h }),
      // The tracks of the Music Friday of the streamer, if they have one, and their covers on one picture
      friday: el.dataset.friday ? JSON.parse(el.dataset.friday) : null,
      // Where the mouse is on the card, in its units, or null
      pointer: null,
    };
    const { friday } = this.context;
    if (friday) {
      friday.sprite = new Sprite(friday.sprite);
      this.context.blocks = new Blocks();
    }
    this.hits = [];
    this.playCovers = playCovers(this.cards);
    this.spectrum = new Spectrum();
    this.player = new Player(this);
    coverUrls(this.cards).forEach((url) => this.context.covers.load(url));

    this.screen = new Screen(el.querySelector("[data-screen]"), { cols: COLS, rows: ROWS, grow: true });
    fonts();
    this.loud = false;
    loudFont().then(() => (this.loud = true));
    this.reduced = this.context.reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    // Off, the progress bar still fills but the viewer moves to the next card
    this.autoplay = el.dataset.autoplay !== "false";
    this.index = 0;
    this.step = 0;
    this.elapsed = 0;
    this.stepAt = 0;
    // ?card=<page> or ?card=last: the start button opens this card. It still takes a click, without which the browser
    // plays no sound. Opened this way, the cards stay out of the statistics.
    this.opening = opening(this.cards.length);
    this.partial = this.opening !== null;

    el.querySelectorAll("[data-step]").forEach((button) =>
      button.addEventListener("click", (event) => {
        // Over the card, a click on an album cover plays it and does not turn the page. An address opens in a new
        // tab: the retrospective stays where it is.
        const hit = button.classList.contains("wrapped-streamer-tap") && this.hit(event);
        if (hit?.url) window.open(hit.url, "_blank", "noopener");
        else if (hit && "run" in hit) hit.run?.();
        else if (hit) this.player.listen(hit.key);
        else this.go(Number(button.dataset.step));
      }),
    );
    el.querySelectorAll(".wrapped-streamer-tap").forEach((tap) =>
      tap.addEventListener("mousemove", (event) => {
        this.context.pointer = this.locate(event);
        const hit = this.hit(event);
        tap.style.cursor = !hit ? "" : hit.run === null ? "default" : "pointer";
      }),
    );
    el.querySelector(".wrapped-streamer-stage").addEventListener("mouseleave", () => (this.context.pointer = null));
    // The covers as they are, for the chat to see them, or as pixels: on every card until the next click
    const sharp = el.querySelector("[data-sharp]");
    sharp.addEventListener("click", (event) => {
      // Clicked with the mouse, it lets the focus go: the arrows that follow would frame it
      if (event.detail) sharp.blur();
      this.context.covers.sharp = !this.context.covers.sharp;
      sharp.setAttribute("aria-pressed", String(this.context.covers.sharp));
    });
    el.querySelector("[data-start]").addEventListener("click", () => this.go(1));
    const check = el.querySelector("[data-listen]");
    check.addEventListener("click", () => this.player.listen(check.dataset.listen));
    // The song is several megabytes: it is in the cache of the browser by the time its card comes
    const { song } = this.cards[this.cards.length - 1];
    if (song) fetch(song).then((response) => response.arrayBuffer()).catch(() => {});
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
        if (this.autoplay && this.elapsed - this.stepAt >= length) this.go(1);
      }
      this.draw(now);
      this.rehearse();
    };
    this.show(0);
    this.raf = requestAnimationFrame(this.frame);
  },

  destroyed() {
    cancelAnimationFrame(this.raf);
    window.removeEventListener("keydown", this.onKey);
    this.player.destroy();
  },

  // Where the pointer is on the card: the canvas is scaled to fit the window, its frame centred
  locate({ clientX, clientY }) {
    const s = this.screen;
    const box = s.canvas.getBoundingClientRect();
    const scale = Math.min(box.width / s.cols, box.height / s.h);
    const x = (clientX - box.left - (box.width - s.cols * scale) / 2) / scale - s.ox;
    const y = (clientY - box.top - (box.height - s.h * scale) / 2) / scale;
    return { x, y };
  },

  // What can be listened to under the pointer, if anything
  hit(event) {
    const { x, y } = this.locate(event);
    return this.hits.find((hit) => x >= hit.x && x < hit.x + hit.w && y >= hit.y && y < hit.y + hit.h);
  },

  // Prints the type of the closing card a little at each frame, again when the size of the card changes
  rehearse() {
    if (this.reduced || !this.loud) return;
    const size = `${this.screen.unit}|${this.screen.h}`;
    if (this.rehearsedAt !== size) {
      const card = this.cards[this.cards.length - 1];
      this.rehearsedAt = size;
      this.rehearsal = scene(card).rehearse?.(this.screen, card, this.context);
    }
    const until = performance.now() + REHEARSAL_MS;
    while (this.rehearsal && performance.now() < until) if (this.rehearsal.next().done) this.rehearsal = null;
  },

  // The last step of a card with several
  lastStep(index) {
    return (this.cards[index].steps || 1) - 1;
  },

  // Forward uncovers what is left of the card before moving on; back covers it again, then returns to the
  // previous card as it was left
  go(direction) {
    if (direction > 0) {
      if (this.index === 0 && this.opening !== null) {
        const index = this.opening;
        this.opening = null;
        this.show(index);
      } else if (this.step < this.lastStep(this.index)) this.reveal(this.step + 1);
      else if (this.index < this.cards.length - 1) this.show(this.index + 1);
      else if (this.cards[this.index].song && this.at < ANNOUNCE) this.skipTo(ANNOUNCE);
    } else if (this.step > 0) {
      this.player.stop();
      this.reveal(this.step - 1);
    } else if (this.index > 0) this.show(this.index - 1, this.lastStep(this.index - 1));
  },

  show(index, step = 0) {
    // The outgoing frame dissolves into the new card
    if (this.screen.h) this.screen.snapshot();
    this.changed = performance.now();
    this.index = index;
    this.elapsed = 0;
    if (index > 0 && !this.partial) seen(this, index);
    // Music shared with the card coming up plays on; anything else stops
    if (this.cards[index].autoplay !== this.player.playing) this.player.stop();
    // While waiting, the buttons to start and to test the sound are the only controls on the page
    const waiting = this.cards[index].type === "waiting";
    this.el.querySelector("[data-waiting]").hidden = !waiting;
    this.el.querySelectorAll(".wrapped-streamer-tap, .wrapped-streamer-controls").forEach((control) => (control.hidden = waiting));

    // The waiting card is number 0, before the cards of the year
    const count = this.cards.length;
    this.el.querySelector("[data-page]").textContent = `${String(index).padStart(2, "0")} / ${String(count - 1).padStart(2, "0")}`;
    this.reveal(step);
  },

  reveal(step) {
    this.step = step;
    this.stepAt = this.elapsed;

    const end = this.index === this.cards.length - 1 && step === this.lastStep(this.index) && !this.cards[this.index].song;
    this.el.querySelectorAll(".wrapped-streamer-controls [data-step]").forEach((button) => {
      const direction = Number(button.dataset.step);
      button.disabled = (direction < 0 && this.index === 0) || (direction > 0 && end);
    });
    // The closing card is moved by its song
    const { song } = this.cards[this.index];
    if (song && this.player.playing !== "song") this.sing(song);
    // Some cards have their music: it starts once they are uncovered, still within the click or key that did it
    const { autoplay } = this.cards[this.index];
    if (autoplay && autoplay !== this.player.playing && step === this.lastStep(this.index)) this.player.listen(autoplay);
  },

  sing(url) {
    unlock();
    this.player.stop();
    this.player.playing = "song";
    // Seconds into the song, where it was last heard and when, and whether it could not be heard
    this.at = 0;
    this.heard = 0;
    this.heardAt = 0;
    this.silent = false;
    this.silentFrom = SONG_WAIT_MS;
    this.player.sound.play([url], 0, { loop: false });
  },

  // The clock of the closing card: the song itself, so that nothing drifts; its own when there is no sound
  songTime() {
    const heard = this.silent ? null : this.player.sound.time();
    if (heard !== null) {
      this.heard = this.at = heard;
      this.heardAt = this.elapsed;
    } else if (!this.silent && this.heard > 0 && this.heard > this.player.sound.duration() - 1) {
      // Over: the card stays as it ended, under a sky that still moves
      this.at = this.heard + (this.elapsed - this.heardAt) / 1000;
    } else if (this.silent || (this.heard === 0 && this.elapsed > SONG_WAIT_MS)) {
      if (!this.silent) this.player.sound.fadeOut();
      this.silent = true;
      this.at = (this.elapsed - this.silentFrom) / 1000;
    }
    return this.at;
  },

  skipTo(seconds) {
    if (this.silent) this.silentFrom = this.elapsed - seconds * 1000;
    else this.player.sound.seek(seconds);
  },

  draw(now) {
    const s = this.screen;
    const card = this.cards[this.index];
    const current = scene(card);
    const t = this.reduced ? SETTLED_S : card.song ? this.songTime() : this.elapsed / 1000;

    s.begin();
    this.hits = [];
    this.context.step = this.step;
    this.context.playing = this.player.playing;
    this.context.since = this.reduced ? SETTLED_S : (this.elapsed - this.stepAt) / 1000;
    current.draw(s, card, t, this.context);
    this.frameOfPlaying(s);
    if (!["waiting", "finale"].includes(card.type)) this.foot(s);
    // Not on the waiting card: the song there only tests the sound
    if (this.player.playing && !this.reduced && card.type !== "waiting") this.behind(s, now);
    s.compose();

    if (!this.reduced) s.dissolve((now - this.changed) / DISSOLVE_MS);
    this.progress(s, current);
  },

  // The spectrum over the backdrop, before the pixels and the type are laid on it
  behind(s, now) {
    const height = Math.round(s.h * SPECTRUM_HEIGHT);
    this.spectrum.tint(tinted(this.context.covers, this.playCovers.get(this.player.playing), PALETTES.plum));
    const frame = this.spectrum.draw(analyser(), now / 1000, s.cols * s.unit, height * s.unit);
    if (!frame) return;

    s.ctx.save();
    s.ctx.globalCompositeOperation = "screen";
    s.ctx.globalAlpha = SPECTRUM_ALPHA;
    s.ctx.drawImage(frame, -s.ox, s.h - height, s.cols, height);
    s.ctx.restore();
  },

  // A frame around the album being played: singles and tracks, whose keys are words, get none
  frameOfPlaying(s) {
    for (const { key, x, y, w, h } of this.hits) {
      if (key !== this.player.playing || typeof key === "string") continue;
      s.rect(x - 1, y - 1, w + 2, 1, s.ink);
      s.rect(x - 1, y + h, w + 2, 1, s.ink);
      s.rect(x - 1, y - 1, 1, h + 2, s.ink);
      s.rect(x + w, y - 1, 1, h + 2, s.ink);
    }
  },

  // Where the card comes from, in the margin at the bottom; the controls between the arrows say which one it is
  foot(s) {
    const style = { size: 3.6, mono: true, color: s.ink, alpha: 0.6, spacing: 0.2 };
    // The frame of the card is centred in a wider window: the foot keeps to the edge
    s.front.type(`WRAPPED ${this.context.year} · ${(this.context.streamer || "").toUpperCase()}`, 10 - s.ox, s.h - 10, style);
  },

  // One segment per card of the year along the top of the window (drawn after the frame: in pixels of the whole grid)
  progress(s, current) {
    if (this.index === 0) return;
    const count = this.cards.length - 1;
    const gap = 1.5;
    const width = (s.cols - 20 - (count - 1) * gap) / count;
    const done = this.reduced ? 1 : Math.min(1, (this.elapsed - this.stepAt) / (current.duration * 1000));

    for (let i = 0; i < count; i++) {
      const x = 10 + i * (width + gap);
      s.back.rect(x, 4, width, 1, s.ink, 0.28);
      if (i < this.index) s.back.rect(x, 4, i < this.index - 1 ? width : width * done, 1, s.ink);
    }
  },
};
