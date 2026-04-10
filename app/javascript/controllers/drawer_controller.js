import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["panel", "backdrop"]

  open() {
    this.panelTarget.hidden = false
    // Force reflow so transition plays
    this.panelTarget.offsetHeight
    this.panelTarget.querySelector("[data-drawer-slide]").classList.remove("translate-x-full")
    this.panelTarget.querySelector("[data-drawer-slide]").classList.add("translate-x-0")
    this.backdropTarget.hidden = false
  }

  close() {
    this.panelTarget.querySelector("[data-drawer-slide]").classList.add("translate-x-full")
    this.panelTarget.querySelector("[data-drawer-slide]").classList.remove("translate-x-0")
    this.backdropTarget.hidden = true
    // Hide after transition
    setTimeout(() => { this.panelTarget.hidden = true }, 300)
    // Remove one-time token display
    this.panelTarget.querySelector("[data-testid='new-token-display']")?.remove()
  }

  toggle() {
    if (this.panelTarget.hidden) {
      this.open()
    } else {
      this.close()
    }
  }
}
