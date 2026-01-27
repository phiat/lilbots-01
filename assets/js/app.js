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

// Include phoenix_html to handle method=PUT/DELETE in forms and buttons.
import "phoenix_html"
// Establish Phoenix Socket and LiveView configuration.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/lilbots"
import topbar from "../vendor/topbar"

// Custom hooks for Lilbots
const Hooks = {
  CopyToClipboard: {
    mounted() {
      this.el.addEventListener("click", () => {
        const content = this.el.dataset.content
        navigator.clipboard.writeText(content).then(() => {
          // Visual feedback - change button text temporarily
          const originalText = this.el.innerText
          this.el.innerText = "COPIED!"
          this.el.classList.remove("text-[#aa66ff]", "border-[#aa66ff]")
          this.el.classList.add("text-[#00ff88]", "border-[#00ff88]")
          setTimeout(() => {
            this.el.innerText = originalText
            this.el.classList.remove("text-[#00ff88]", "border-[#00ff88]")
            this.el.classList.add("text-[#aa66ff]", "border-[#aa66ff]")
          }, 1500)
        }).catch(err => {
          console.error("Failed to copy text: ", err)
          this.el.innerText = "ERROR"
          setTimeout(() => {
            this.el.innerText = "COPY"
          }, 1500)
        })
      })
    }
  },

  // Auto-scroll streaming content to bottom as tokens arrive
  AutoScroll: {
    mounted() {
      this.scrollToBottom()
    },
    updated() {
      this.scrollToBottom()
    },
    scrollToBottom() {
      this.el.scrollTop = this.el.scrollHeight
    }
  },

  // Tutorial hook - tracks tutorial completion state
  // Tutorial only shows when user clicks HELP button
  Tutorial: {
    mounted() {
      // No auto-show - tutorial only opens via HELP button click
    }
  },

  // Wire position tracker - gets actual DOM positions of status indicators
  WireTracker: {
    mounted() {
      this.updatePositions()
      // Update on resize and zoom
      this.resizeObserver = new ResizeObserver(() => this.updatePositions())
      this.resizeObserver.observe(document.body)
      this.handleResize = () => this.updatePositions()
      window.addEventListener("resize", this.handleResize)
    },

    updated() {
      // Small delay to let DOM settle after LiveView update
      setTimeout(() => this.updatePositions(), 50)
    },

    destroyed() {
      if (this.resizeObserver) {
        this.resizeObserver.disconnect()
      }
      window.removeEventListener("resize", this.handleResize)
    },

    updatePositions() {
      const container = this.el
      const containerRect = container.getBoundingClientRect()
      const positions = {}

      // Find all agent cards with connection ports
      container.querySelectorAll("[data-agent-id]").forEach(card => {
        const agentId = card.dataset.agentId
        // Use connection-port instead of status-indicator
        const port = card.querySelector(".connection-port")

        if (port) {
          const rect = port.getBoundingClientRect()
          // Position relative to the wire container
          positions[agentId] = {
            x: rect.left - containerRect.left + rect.width / 2,
            y: rect.top - containerRect.top + rect.height / 2
          }
        }
      })

      // Send positions to LiveView
      this.pushEvent("wire_positions_updated", { positions })
    }
  },

  // Tutorial highlight hook - highlights UI elements during tutorial
  TutorialHighlight: {
    mounted() {
      this.highlightElement = null
      this.updateHighlight()
    },

    updated() {
      this.updateHighlight()
    },

    destroyed() {
      this.removeHighlight()
      // Mark tutorial as completed when modal is destroyed (user finished/skipped)
      localStorage.setItem("lilbots_tutorial_completed", "true")
    },

    updateHighlight() {
      const selector = this.el.dataset.selector
      this.removeHighlight()

      if (selector) {
        const targetEl = document.querySelector(selector)
        if (targetEl) {
          // Add highlight ring effect
          this.highlightElement = targetEl
          targetEl.classList.add("tutorial-highlight")

          // Scroll element into view smoothly
          targetEl.scrollIntoView({ behavior: "smooth", block: "center" })
        }
      }
    },

    removeHighlight() {
      if (this.highlightElement) {
        this.highlightElement.classList.remove("tutorial-highlight")
        this.highlightElement = null
      }
      // Also clean up any lingering highlights
      document.querySelectorAll(".tutorial-highlight").forEach(el => {
        el.classList.remove("tutorial-highlight")
      })
    }
  }
}

const csrfTokenMeta = document.querySelector("meta[name='csrf-token']")
const csrfToken = csrfTokenMeta ? csrfTokenMeta.getAttribute("content") : null
const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {...colocatedHooks, ...Hooks},
})

// Show progress bar on live navigation and form submits
topbar.config({barColors: {0: "#29d"}, shadowColor: "rgba(0, 0, 0, .3)"})
window.addEventListener("phx:page-loading-start", _info => topbar.show(300))
window.addEventListener("phx:page-loading-stop", _info => topbar.hide())

// connect if there are any LiveViews on the page
liveSocket.connect()

// expose liveSocket on window for web console debug logs and latency simulation:
// >> liveSocket.enableDebug()
// >> liveSocket.enableLatencySim(1000)  // enabled for duration of browser session
// >> liveSocket.disableLatencySim()
window.liveSocket = liveSocket

// The lines below enable quality of life phoenix_live_reload
// development features:
//
//     1. stream server logs to the browser console
//     2. click on elements to jump to their definitions in your code editor
//
if (process.env.NODE_ENV === "development") {
  window.addEventListener("phx:live_reload:attached", ({detail: reloader}) => {
    // Enable server log streaming to client.
    // Disable with reloader.disableServerLogs()
    reloader.enableServerLogs()

    // Open configured PLUG_EDITOR at file:line of the clicked element's HEEx component
    //
    //   * click with "c" key pressed to open at caller location
    //   * click with "d" key pressed to open at function component definition location
    let keyDown
    window.addEventListener("keydown", e => keyDown = e.key)
    window.addEventListener("keyup", _e => keyDown = null)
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

