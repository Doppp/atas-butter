import { Controller } from "@hotwired/stimulus"

// Collapses the sidebar to an icon rail. The choice is kept in a cookie so the
// server renders the same state on the next page (no flash during Turbo visits).
export default class extends Controller {
  static targets = ["toggle"]

  toggle() {
    const collapsed = this.element.dataset.collapsed !== "true"
    this.element.dataset.collapsed = collapsed
    this.toggleTarget.setAttribute("aria-expanded", !collapsed)
    const label = `${collapsed ? "Expand" : "Collapse"} sidebar`
    this.toggleTarget.setAttribute("aria-label", label)
    this.toggleTarget.title = `${label} (\\)`
    document.cookie = `sidebar=${collapsed ? "collapsed" : "expanded"}; path=/; max-age=31536000; samesite=lax`
  }
}
