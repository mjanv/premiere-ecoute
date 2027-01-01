// Moves the albums of the planning: from the backlog to a day, from a day to another, before or after another album of a day
// (on its left or right half), or back to the backlog. An album is a `data-pick`, a day a `data-day`, the backlog the `data-backlog`. What is done without a mouse is in
// the modal of each album.
export const PickDrag = {
  mounted() {
    this.pick = null;
    const on = (name, listener) => this.el.addEventListener(name, listener);

    on("dragstart", (event) => {
      const pick = event.target.closest?.("[data-pick]");
      if (!pick) return;
      this.pick = { id: pick.dataset.pick, from: pick.dataset.from || "" };
      event.dataTransfer.effectAllowed = "move";
      event.dataTransfer.setData("text/plain", pick.title || pick.dataset.pick);
      event.dataTransfer.setDragImage(pick, 24, 24);
      pick.classList.add("is-dragged");
      // Once the image of what is dragged is taken
      requestAnimationFrame(() => this.pick && this.show());
    });

    on("dragover", (event) => {
      const target = this.target(event);
      this.mark(target);
      if (!target) return;
      event.preventDefault();
      event.dataTransfer.dropEffect = "move";
    });

    on("drop", (event) => {
      const target = this.target(event);
      if (!target) return;
      event.preventDefault();
      const before = this.before(event);
      const { id } = this.pick;
      this.clear();
      if (before !== id) this.pushEvent("plan", { id, date: target.dataset.day || null, before });
    });

    on("dragend", () => this.clear());
  },

  // LiveView puts its own classes back when the page changes during a drag
  updated() {
    if (this.pick) this.show();
  },

  target(event) {
    return this.pick && event.target.closest?.("[data-day]:not(.month-day-past), [data-backlog]");
  },

  // The album the dragged one goes before, none when it goes last
  before(event) {
    const over = event.target.closest("[data-day] [data-pick]");
    if (!over) return undefined;
    const { left, width } = over.getBoundingClientRect();
    return (event.clientX < left + width / 2 ? over : over.nextElementSibling)?.dataset.pick;
  },

  show() {
    this.el.classList.add("is-dragging");
    // The dates are written from the year to the day, so they compare as texts
    this.el.querySelectorAll("[data-day]").forEach((day) => day.classList.toggle("is-early", day.dataset.day < this.pick.from));
  },

  mark(target) {
    this.el.querySelectorAll(".is-over").forEach((el) => el !== target && el.classList.remove("is-over"));
    target?.classList.add("is-over");
  },

  clear() {
    this.pick = null;
    this.mark(null);
    this.el.classList.remove("is-dragging");
    this.el.querySelectorAll(".is-early, .is-dragged").forEach((el) => el.classList.remove("is-early", "is-dragged"));
  },
};
