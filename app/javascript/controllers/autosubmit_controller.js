import { Controller } from "@hotwired/stimulus"

// Submits its form after the user stops typing or changes a select. Used for
// list filters (targeting a Turbo Frame) and the live order quote (Turbo Stream).
export default class extends Controller {
  static values = { delay: { type: Number, default: 250 }, url: String }

  submit() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => {
      if (this.hasUrlValue) {
        const form = this.element
        const body = new FormData(form)
        fetch(this.urlValue, { method: "POST", body, headers: { Accept: "text/vnd.turbo-stream.html", "X-CSRF-Token": document.querySelector("meta[name=csrf-token]")?.content } })
          .then((r) => r.text()).then((html) => Turbo.renderStreamMessage(html))
      } else {
        this.element.requestSubmit()
      }
    }, this.delayValue)
  }
}
