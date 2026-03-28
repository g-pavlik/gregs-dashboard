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

  #onEnd() {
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
}
