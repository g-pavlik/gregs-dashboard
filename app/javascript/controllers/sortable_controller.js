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
    const children = this.#childrenOf(row)
    this.prioritizedTarget.appendChild(row)
    children.forEach((r) => this.prioritizedTarget.appendChild(r))
    this.#updateButtons(row, "prioritized")
    this.#persistOrder()
  }

  demote(event) {
    const row = event.target.closest("tr")
    const children = this.#childrenOf(row)
    const first = this.unprioritizedTarget.firstChild
    this.unprioritizedTarget.insertBefore(row, first)
    this.#insertChildrenAfter(row, children)
    this.#updateButtons(row, "unprioritized")
    this.#persistOrder()
  }

  moveUp(event) {
    const row = event.target.closest("tr")
    const children = this.#childrenOf(row)
    // Find previous root row (skip child rows)
    let prev = row.previousElementSibling
    while (prev && prev.dataset.parentId) {
      prev = prev.previousElementSibling
    }
    if (prev) {
      row.parentNode.insertBefore(row, prev)
      this.#insertChildrenAfter(row, children)
      this.#persistOrder()
    }
  }

  moveDown(event) {
    const row = event.target.closest("tr")
    const children = this.#childrenOf(row)
    // Find next root row (skip child rows of current row)
    const lastChild = children.length ? children[children.length - 1] : row
    let next = lastChild.nextElementSibling
    if (next) {
      // Skip over the next root's children to find insertion point
      let insertAfter = next
      let sibling = next.nextElementSibling
      while (sibling && sibling.dataset.parentId) {
        insertAfter = sibling
        sibling = sibling.nextElementSibling
      }
      insertAfter.after(row)
      this.#insertChildrenAfter(row, children)
      this.#persistOrder()
    }
  }

  // Get child rows (rows with data-parent-id) immediately following a root row
  #childrenOf(rootRow) {
    const children = []
    let sibling = rootRow.nextElementSibling
    while (sibling && sibling.dataset.parentId) {
      children.push(sibling)
      sibling = sibling.nextElementSibling
    }
    return children
  }

  #insertChildrenAfter(row, children) {
    let prev = row
    children.forEach((r) => {
      prev.after(r)
      prev = r
    })
  }

  #onEnd() {
    this.#persistOrder()
  }

  #persistOrder() {
    const ids = Array.from(this.prioritizedTarget.children)
      .filter((row) => row.dataset.id)
      .map((row) => row.dataset.id)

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
