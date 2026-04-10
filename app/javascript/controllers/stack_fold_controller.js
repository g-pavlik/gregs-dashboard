import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["toggle"]

  connect() {
    this.folded = false
  }

  toggle() {
    this.folded = !this.folded

    // Hide/show all child rows (rows with data-parent-id)
    this.element.querySelectorAll("tr[data-parent-id]").forEach(row => {
      row.hidden = this.folded
    })

    // Update toggle indicator
    if (this.hasToggleTarget) {
      this.toggleTarget.textContent = this.folded ? "▸" : "▾"
    }
  }
}
