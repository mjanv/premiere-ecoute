import { Sound, unlock } from "./sound";

// The player of previews (`PreviewPlayer` component): what is clicked is asked to the server by its key, then plays track
// after track, looping, until it is clicked again or stopped. The player names the track, skips to the one before or
// after, and stops. Shared by the Wrapped of a streamer and the public home page.
export class Player {
  // `hook` is the LiveView hook of a page that holds the player and answers to "listen" with the tracks of a key
  constructor(hook) {
    this.hook = hook;
    this.el = hook.el.querySelector("[data-player]");
    // The key of what is playing, or about to
    this.playing = null;
    this.tracks = [];
    this.sound = new Sound((position) => this.show(position));
    this.skips = this.el.querySelectorAll("[data-skip]");
    this.skips.forEach((button) => button.addEventListener("click", () => this.sound.skip(Number(button.dataset.skip))));
    this.el.querySelector("[data-stop]").addEventListener("click", () => this.stop());
  }

  // Plays what was clicked; clicked again, stops
  listen(key) {
    if (this.playing === key) return this.stop();

    // Inside the click, or the browser keeps the sound off
    unlock();
    this.stop();
    this.playing = key;
    this.hook.pushEvent("listen", { key }, ({ tracks }) => {
      // Another click or another card since this one
      if (this.playing !== key) return;
      if (!tracks.length) return (this.playing = null);
      this.tracks = tracks;
      this.sound.play(tracks.map((track) => track.url));
      this.skips.forEach((button) => (button.hidden = tracks.length < 2));
      this.el.hidden = false;
    });
  }

  show(position) {
    const track = this.tracks[position];
    this.el.querySelector("[data-number]").textContent = track?.number ? String(track.number).padStart(2, "0") : "";
    this.el.querySelector("[data-title]").textContent = track?.name || "";
    this.el.querySelector("[data-artist]").textContent = track?.artist || "";
  }

  stop() {
    this.playing = null;
    this.sound.fadeOut();
    this.el.hidden = true;
  }

  destroy() {
    this.playing = null;
    this.sound.destroy();
  }
}
