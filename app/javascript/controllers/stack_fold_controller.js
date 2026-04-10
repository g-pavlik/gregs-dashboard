import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["toggle"]

  connect() {
    this.folded = false
  }

  toggle() {
    this.folded = !this.folded

    // Hide/show child rows after the first one (first child stays visible)
    const children = Array.from(this.element.querySelectorAll("tr[data-parent-id]"))
    children.forEach((row, i) => {
      if (i > 0) row.classList.toggle("hidden", this.folded)
    })

    // Update toggle indicator
    if (this.hasToggleTarget) {
      this.toggleTarget.textContent = this.folded ? "▸" : "▾"
    }
  }
}
