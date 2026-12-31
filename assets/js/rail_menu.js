// The menu of a section of the rail, with its pages. A mouse opens it by going over the section, and a click goes to the
// first page. Without a mouse, the first press opens it.

// Time to reach the menu with the mouse across the next section, in milliseconds
const LEAVE_DELAY = 180;

export function railMenu() {
  return {
    open: false,
    mouse: false,
    timer: null,

    show() {
      clearTimeout(this.timer);
      this.open = true;
      // The menu is fixed, as the rail would cut it: it is put next to the section, or higher to fit in the window
      this.$nextTick(() => {
        const { link, pages } = this.$refs;
        const top = Math.min(link.getBoundingClientRect().top, window.innerHeight - pages.offsetHeight);
        pages.style.top = `${Math.max(0, top)}px`;
      });
    },

    enter(event) {
      if (event.pointerType === "mouse") this.show();
    },

    leave(event) {
      if (event.pointerType === "mouse") this.timer = setTimeout(() => (this.open = false), LEAVE_DELAY);
    },

    press(event) {
      this.mouse = event.pointerType === "mouse";
    },

    toggle(event) {
      // A click of the keyboard has no `detail`
      if (this.open || (this.mouse && event.detail > 0)) return;
      event.preventDefault();
      this.show();
    },

    blur(event) {
      if (event.relatedTarget && !this.$root.contains(event.relatedTarget)) this.open = false;
    },

    escape() {
      if (!this.open) return;
      this.open = false;
      this.$refs.link.focus();
    },
  };
}
