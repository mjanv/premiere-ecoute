import { Howl, Howler } from "howler";

// Sound of a Wrapped, shared by every render: the 30 s previews playing behind the cards.

const VOLUME = 0.55;
// Fade-in of the first track of a card, and of each next track of the same card
const FADE_IN_MS = 1500;
const NEXT_FADE_IN_MS = 300;

// Played through Web Audio: one tap unlocks every later track, where Safari wants a tap for each
// <audio> element, and iPads honour the fades.

// A few samples of silence, to set Howler up
const SILENCE = "data:audio/wav;base64,UklGRigAAABXQVZFZm10IBIAAAABAAEARKwAAIhYAQACABAAAABkYXRhAgAAAAEA";

// To call from the tap that starts a Wrapped: browsers only let sound start from a user action, and
// the previews may arrive after it.
export const unlock = () => {
  // A suspended context would need another tap
  Howler.autoSuspend = false;
  // The first Howl creates the audio context, and on some devices replaces it: do it inside the tap
  new Howl({ src: [SILENCE], format: ["wav"] });
  const context = Howler.ctx;
  if (!context) return;

  const source = context.createBufferSource();
  source.buffer = context.createBuffer(1, 1, 22050);
  source.connect(context.destination);
  source.start(0);
  context.resume();
};

// The tracks of one card at a time: each one plays to its end, then the next, back to the first after
// the last; a card with one track loops it, unless told to play it once. A Howl can play several overlapping instances of itself,
// so every call targets the single instance id started here; an outgoing track only lives for its fade-out.
export class Sound {
  // `onTrack` is told the position of each track of a card as it starts to load
  constructor(onTrack = () => {}) {
    this.onTrack = onTrack;
    this.key = null;
    this.list = [];
    this.howl = null;
    this.id = null;
    this.frozen = false;
  }

  // Crossfades to the tracks of a card; keeps playing when the next card has the same ones or none.
  play(urls, fadeIn = FADE_IN_MS, { loop = true } = {}) {
    const list = (urls || []).filter(Boolean);
    const key = list.join(" ");
    if (!list.length || key === this.key) return;

    this.fadeOut();
    this.key = key;
    this.list = list;
    this.loop = loop;
    this.load(0, fadeIn);
  }

  load(position, fadeIn) {
    this.position = position;
    this.onTrack(position);
    const single = this.list.length === 1;
    const howl = new Howl({ src: [this.list[position]], format: ["mp3"], loop: single && this.loop, volume: 0 });
    // Only the track still playing moves on: one fading out after a change of card does not
    if (!single) howl.on("end", () => this.howl === howl && this.next(howl, position));

    this.howl = howl;
    this.id = null;
    this.fadeIn = fadeIn;
    if (!this.frozen) this.start();
  }

  next(howl, position, step = 1) {
    howl.unload();
    this.load((position + step + this.list.length) % this.list.length, NEXT_FADE_IN_MS);
  }

  // Cuts to the next track of the card, or back to the one before with -1, when it has another one
  skip(step = 1) {
    if (this.howl && this.list.length > 1) this.next(this.howl, this.position, step);
  }

  start() {
    this.id = this.howl.play();
    this.howl.fade(0, VOLUME, this.fadeIn, this.id);
  }

  fadeOut() {
    const old = this.howl;
    const id = this.id;
    this.howl = null;
    this.key = null;
    this.list = [];
    this.id = null;
    if (!old) return;

    // A paused or never-started preview has nothing to fade
    if (id === null || !old.playing(id)) return old.unload();

    // Fast navigation: never more than one preview fading out
    this.outgoing?.unload();
    this.outgoing = old;
    old.fade(old.volume(id), 0, 1200, id);
    setTimeout(() => {
      old.unload();
      if (this.outgoing === old) this.outgoing = null;
    }, 1300);
  }

  // Where the track is as it is heard, in seconds, to move with it; null while it does not play
  time() {
    if (!this.howl || this.id === null || this.howl.state() !== "loaded" || !this.howl.playing(this.id)) return null;
    const at = this.howl.seek(this.id);
    return typeof at === "number" ? Math.max(0, at - (Howler.ctx?.outputLatency || 0)) : null;
  }

  duration() {
    return this.howl?.duration() || 0;
  }

  seek(seconds) {
    if (this.time() !== null) this.howl.seek(seconds, this.id);
  }

  freeze(frozen) {
    this.frozen = frozen;
    if (!this.howl) return;

    if (frozen) {
      if (this.id !== null) this.howl.pause(this.id);
    } else if (this.id === null) {
      this.start();
    } else if (!this.howl.playing(this.id)) {
      this.howl.play(this.id);
    }
  }

  destroy() {
    this.howl?.unload();
    this.outgoing?.unload();
  }
}

// What is being heard, to draw it: every preview goes through Howler's master gain. Null before the
// first `unlock`. Howler may replace its audio context, so the node follows the current one.
let listening = null;
export const analyser = () => {
  const context = Howler.ctx;
  if (!context || !Howler.masterGain) return null;

  if (listening?.context !== context) {
    listening = context.createAnalyser();
    listening.fftSize = 2048;
    listening.smoothingTimeConstant = 0.8;
    Howler.masterGain.connect(listening);
  }
  return listening;
};

// Mutes or unmutes every preview at once
export const mute = (muted) => Howler.mute(muted);
