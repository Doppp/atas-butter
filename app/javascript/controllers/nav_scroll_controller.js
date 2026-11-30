import { Controller } from "@hotwired/stimulus"

// Phone nav scrolls sideways; keep the current section visible.
export default class extends Controller {
  connect() {
    const current = this.element.querySelector("[aria-current=page]")
    if (current) this.element.scrollLeft = current.offsetLeft - this.element.clientWidth / 2 + current.clientWidth / 2
  }
}
