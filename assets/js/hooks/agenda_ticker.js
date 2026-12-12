// Agenda OBS overlay: when the tickets overflow the viewport, scroll the list down and back in a loop.
// The distance and a steady speed go to CSS variables; .is-scrolling turns the animation on.
const SPEED = 30 // px per second

export const AgendaTicker = {
  mounted() {
    this.measure = () => {
      const list = this.el.firstElementChild
      if (!list) return
      const distance = list.scrollHeight - this.el.clientHeight
      if (distance > 0) {
        // Moving takes 2 x 38% of the loop (down and back), the rest is pauses at both ends.
        const duration = (2 * distance) / SPEED / 0.76
        this.el.style.setProperty("--ticker-distance", `${distance}px`)
        this.el.style.setProperty("--ticker-duration", `${duration.toFixed(1)}s`)
        this.el.classList.add("is-scrolling")
      } else {
        this.el.classList.remove("is-scrolling")
      }
    }
    this.measure()
    this.observer = new ResizeObserver(this.measure)
    this.observer.observe(this.el)
    this.observer.observe(this.el.firstElementChild)
  },
  updated() {
    this.measure()
  },
  destroyed() {
    this.observer?.disconnect()
  }
}
