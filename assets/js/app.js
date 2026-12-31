// If you want to use Phoenix channels, run `mix help phx.gen.channel`
// to get started and then uncomment the line below.
// import "./user_socket.js"

// You can include dependencies in two ways.
//
// The simplest option is to put them in assets/vendor and
// import them using relative paths:
//
//     import "../vendor/some-package.js"
//
// Alternatively, you can `npm install some-package --prefix assets` and import
// them using a path starting with the package name:
//
//     import "some-package"
//
// If you have dependencies that try to import CSS, esbuild will generate a separate `app.css` file.
// To load it, simply add a second `<link>` to your `root.html.heex` file.

import "phoenix_html"
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import Alpine from "alpinejs"
import { railMenu } from "./rail_menu"
import topbar from "../vendor/topbar"
import {Hooks} from "./hooks/index.js"
import {drawPixelCanvases} from "./hooks/pixel_canvas"
import {bind, play, setEnabled} from "cuelume"

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken, timezone: Intl.DateTimeFormat().resolvedOptions().timeZone},
  hooks: Hooks
})

topbar.config({barColors: {0: "rgba(168, 34, 221, 1)"}, shadowColor: "rgba(24, 72, 228, 0.3)"})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

// Firefox closes the socket as soon as a full-page navigation starts (e.g. Twitch/Spotify OAuth
// redirects): hide the connection error flashes (see app.css) while the next page loads. Do not set
// `liveSocket.unloaded` for that: LiveView reloads an unloaded page when its socket opens, which
// cancels the navigation when a link is clicked before the page is connected.
let leaving
window.addEventListener("beforeunload", () => {
  document.documentElement.toggleAttribute("data-leaving", true)
  clearTimeout(leaving)
  // The page is still there when the navigation was cancelled, or was a download
  leaving = setTimeout(() => document.documentElement.toggleAttribute("data-leaving", false), 10000)
})

drawPixelCanvases()
liveSocket.connect()
window.liveSocket = liveSocket

window.Alpine = Alpine
Alpine.data("railMenu", railMenu)
Alpine.start()

// Interaction sound effects (data-cuelume-* attributes), toggled via user profile preference
setEnabled(document.documentElement.dataset.soundEnabled !== "false")
bind()
window.addEventListener("phx:set-sound-enabled", ({detail: {enabled}}) => setEnabled(enabled))
window.addEventListener("phx:play-sound", ({detail: {sound}}) => play(sound))

// The lines below enable quality of life phoenix_live_reload
// development features:
//
//     1. stream server logs to the browser console
//     2. click on elements to jump to their definitions in your code editor
//
if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    // Enable server log streaming to client, disable with reloader.disableServerLogs()
    reloader.enableServerLogs()

    // Open configured PLUG_EDITOR at file:line of the clicked element's HEEx component
    //
    //   * click with "c" key pressed to open at caller location
    //   * click with "d" key pressed to open at function component definition location
    let keyDown
    window.addEventListener("keydown", e => keyDown = e.key)
    window.addEventListener("keyup", e => keyDown = null)
    window.addEventListener("click", e => {
      if(keyDown === "c"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtCaller(e.target)
      } else if(keyDown === "d"){
        e.preventDefault()
        e.stopImmediatePropagation()
        reloader.openEditorAtDef(e.target)
      }
    }, true)

    window.liveReloader = reloader
  })
}

