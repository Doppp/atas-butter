import { Controller } from "@hotwired/stimulus"

// Global keyboard shortcuts: "g" then a key jumps to a section, "?" shows help.
// Elements can register their own with data-shortcut="a" (clicked when the key is pressed).
const GOTO = { d: "/", o: "/orders", s: "/delivery_slots", p: "/production", m: "/messages",
               n: "/anomalies", a: "/approvals", r: "/agent_runs", e: "/evals", i: "/imports" }

export default class extends Controller {
  connect() {
    this.onKey = this.onKey.bind(this)
    document.addEventListener("keydown", this.onKey)
  }

  disconnect() {
    document.removeEventListener("keydown", this.onKey)
  }

  onKey(event) {
    if (event.metaKey || event.ctrlKey || event.altKey) return
    if (event.target.closest("input, textarea, select, [contenteditable]")) return

    if (this.pendingGoto) {
      this.pendingGoto = false
      const path = GOTO[event.key]
      if (path) { event.preventDefault(); Turbo.visit(path) }
      return
    }
    if (event.key === "g") { this.pendingGoto = true; setTimeout(() => (this.pendingGoto = false), 1200); return }

    const target = document.querySelector(`[data-shortcut="${CSS.escape(event.key)}"]:not([disabled])`)
    if (target) { event.preventDefault(); target.click() }
  }
}
