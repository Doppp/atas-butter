import { Controller } from "@hotwired/stimulus"

// Keyboard review queue: j/k move between pending cards, a approves the focused
// card, r opens its reject form (Enter submits, Esc cancels).
export default class extends Controller {
  static targets = ["item"]

  connect() {
    this.onKey = this.onKey.bind(this)
    document.addEventListener("keydown", this.onKey)
  }

  disconnect() {
    document.removeEventListener("keydown", this.onKey)
  }

  get pending() { return this.itemTargets.filter((el) => el.dataset.pending === "true") }

  get current() { return this.pending.find((el) => el.contains(document.activeElement)) || null }

  onKey(event) {
    if (event.metaKey || event.ctrlKey || event.altKey) return
    if (event.target.closest("input, textarea, select")) {
      if (event.key === "Escape") { event.target.closest("details")?.removeAttribute("open"); this.current?.focus() }
      return
    }
    const items = this.pending
    if (!items.length) return
    const idx = items.indexOf(this.current)
    if (event.key === "j" || event.key === "k") {
      event.preventDefault()
      const next = event.key === "j" ? Math.min(idx + 1, items.length - 1) : Math.max(idx - 1, 0)
      items[idx === -1 ? 0 : next].focus()
      items[idx === -1 ? 0 : next].scrollIntoView({ block: "nearest", behavior: "smooth" })
    } else if (event.key === "a" && idx !== -1) {
      event.preventDefault()
      items[idx].querySelector("[data-queue-approve]")?.click()
      this.focusAfter(items, idx)
    } else if (event.key === "r" && idx !== -1) {
      event.preventDefault()
      const details = items[idx].querySelector("details")
      details.setAttribute("open", "")
      details.querySelector("input[name=reason]")?.focus()
    }
  }

  // After a decision the card re-renders; move focus to the next pending card.
  focusAfter(items, idx) {
    const next = items[idx + 1] || items[idx - 1]
    if (next) setTimeout(() => next.focus(), 50)
  }
}
