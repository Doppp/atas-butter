import { Controller } from "@hotwired/stimulus"

// Info tooltip: shows on hover or keyboard focus (CSS), closes with Escape,
// and flips to stay inside the viewport.
export default class extends Controller {
  static targets = ["tip"]

  show() {
    this.element.classList.remove("tip-dismissed")
    const tip = this.tipTarget
    tip.classList.remove("tip-right")
    requestAnimationFrame(() => {
      if (tip.getBoundingClientRect().right > window.innerWidth - 12) tip.classList.add("tip-right")
    })
  }

  dismiss(event) {
    if (event.key === "Escape") this.element.classList.add("tip-dismissed")
  }
}
