import { Controller } from "@hotwired/stimulus"

// Auto-dismissing toast. Appended by flash or by Turbo Stream responses.
export default class extends Controller {
  static values = { timeout: { type: Number, default: 4500 } }

  connect() {
    this.timer = setTimeout(() => this.dismiss(), this.timeoutValue)
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  dismiss() {
    this.element.classList.add("opacity-0", "translate-y-1", "transition", "duration-200")
    setTimeout(() => this.element.remove(), 200)
  }
}
