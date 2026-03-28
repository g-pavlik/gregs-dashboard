import { Controller } from "@hotwired/stimulus"
import Sortable from "sortablejs"

export default class extends Controller {
  static targets = ["prioritized", "unprioritized"]

  connect() {
    const options = {
      group: "work-items",
      animation: 150,
      handle: "[data-drag-handle]",
      onEnd: this.#onEnd.bind(this)
    }

    this.prioritizedSortable = Sortable.create(this.prioritizedTarget, options)
    this.unprioritizedSortable = Sortable.create(this.unprioritizedTarget, options)
  }

  disconnect() {
    this.prioritizedSortable?.destroy()
    this.unprioritizedSortable?.destroy()
  }

  promote(event) {
    const row = event.target.closest("tr")
    this.prioritizedTarget.appendChild(row)
    this.#updateButtons(row, "prioritized")
    this.#persistOrder()
  }

  demote(event) {
    const row = event.target.closest("tr")
    this.unprioritizedTarget.prepend(row)
    this.#updateButtons(row, "unprioritized")
    this.#persistOrder()
  }

  moveUp(event) {
    const row = event.target.closest("tr")
    const prev = row.previousElementSibling
    if (prev) {
      row.parentNode.insertBefore(row, prev)
      this.#persistOrder()
    }
  }

  moveDown(event) {
    const row = event.target.closest("tr")
    const next = row.nextElementSibling
    if (next) {
      row.parentNode.insertBefore(next, row)
      this.#persistOrder()
    }
  }

  #onEnd() {
    this.#persistOrder()
  }

  #persistOrder() {
    const ids = Array.from(this.prioritizedTarget.children).map(
      (row) => row.dataset.id
    )

    const token = document.querySelector("meta[name='csrf-token']")?.content

    fetch("/work_items/order", {
      method: "PATCH",
      headers: {
        "Content-Type": "application/json",
        "X-CSRF-Token": token
      },
      body: JSON.stringify({ ids })
    })
  }

  #updateButtons(row, section) {
    const btn = row.querySelector("[data-quick-action]")
    if (!btn) return

    if (section === "prioritized") {
      btn.textContent = "×"
      btn.dataset.action = "click->sortable#demote"
      btn.title = "Remove from priorities"
    } else {
      btn.textContent = "+"
      btn.dataset.action = "click->sortable#promote"
      btn.title = "Add to priorities"
    }
  }
}
