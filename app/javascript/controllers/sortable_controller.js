import { Controller } from "@hotwired/stimulus"
import Sortable from "sortablejs"

export default class extends Controller {
  static targets = ["prioritized"]

  connect() {
    this.dragging = false
    this.dragCancelled = false

    const options = {
      group: "work-items",
      animation: 150,
      handle: "[data-drag-handle]",
      onStart: () => { this.dragging = true },
      onEnd: (evt) => {
        const wasCancelled = this.dragCancelled
        this.dragging = false
        this.dragCancelled = false
        if (!wasCancelled) this.#onEnd(evt)
      }
    }

    this.prioritizedSortable = Sortable.create(this.prioritizedTarget, options)

    // Cancel drag and allow morph when a refresh arrives mid-drag
    this.refreshGuard = () => {
      if (this.dragging) {
        this.dragCancelled = true
        this.#cancelActiveDrag()
        this.#showFlash("Drag cancelled — list updated")
      }
    }
    document.addEventListener("turbo:before-render", this.refreshGuard)

    // When a morph arrives during FLIP animation: suppress, overlay, re-request
    this.morphGuard = (event) => {
      if (this.animating && !this.pendingRefresh) {
        event.preventDefault()
        this.pendingRefresh = true
      }
    }
    document.addEventListener("turbo:before-morph-element", this.morphGuard)
  }

  disconnect() {
    this.prioritizedSortable?.destroy()
    document.removeEventListener("turbo:before-render", this.refreshGuard)
    document.removeEventListener("turbo:before-morph-element", this.morphGuard)
  }

  promote(event) {
    const row = event.target.closest("tr")
    const children = this.#childrenOf(row)
    const rows = [row, ...children]

    this.#animate(rows, () => {
      this.prioritizedTarget.appendChild(row)
      children.forEach((r) => this.prioritizedTarget.appendChild(r))
      this.#persistOrder()
    }, () => {
      this.#updateButtons(row, "prioritized")
    })
  }

  demote(event) {
    const row = event.target.closest("tr")
    if (row.hasAttribute("data-tmux")) {
      this.#moveToBottomOfPrioritized(row)
    } else {
      this.#moveToUnprioritized(row)
    }
  }

  archive(event) {
    const row = event.target.closest("tr")
    const children = this.#childrenOf(row)
    const rows = [row, ...children]
    const id = row.dataset.id
    const token = document.querySelector("meta[name='csrf-token']")?.content

    fetch(`/work_items/${id}`, {
      method: "PATCH",
      headers: {
        "Content-Type": "application/json",
        "X-CSRF-Token": token
      },
      body: JSON.stringify({ archived: true })
    }).then(() => {
      rows.forEach(r => {
        r.style.transition = "opacity 300ms ease-out, transform 300ms ease-out"
        r.style.opacity = "0"
        r.style.transform = "translateX(20px)"
      })
      setTimeout(() => {
        rows.forEach(r => r.remove())
        this.#persistOrder()
      }, 300)
    })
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
      const prevChildren = this.#childrenOf(prev)
      const rows = [row, ...children, prev, ...prevChildren]

      this.#animate(rows, () => {
        row.parentNode.insertBefore(row, prev)
        this.#insertChildrenAfter(row, children)
        this.#persistOrder()
      })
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

      const nextChildren = this.#childrenOf(next)
      const rows = [row, ...children, next, ...nextChildren]

      this.#animate(rows, () => {
        insertAfter.after(row)
        this.#insertChildrenAfter(row, children)
        this.#persistOrder()
      })
    }
  }

  // FLIP animation: snapshot positions, mutate DOM, animate from old to new
  // afterAnimate is called once the slide finishes (used to defer button swaps)
  #animate(rows, mutate, afterAnimate) {
    this.animating = true

    // First: capture current positions
    const firstRects = new Map()
    rows.forEach(r => firstRects.set(r, r.getBoundingClientRect()))

    // Mutate DOM
    mutate()

    // Last: capture new positions and Invert+Play
    let pending = 0
    const animated = []
    rows.forEach(r => {
      const first = firstRects.get(r)
      const last = r.getBoundingClientRect()
      const dy = first.top - last.top

      if (Math.abs(dy) < 1) return

      pending++
      r.style.transition = "none"
      r.style.transform = `translateY(${dy}px)`
      animated.push(r)
    })

    if (pending === 0) {
      this.animating = false
      if (this.pendingRefresh) return this.#refreshWithOverlay()
      if (afterAnimate) afterAnimate()
      return
    }

    // Force reflow so the browser registers the initial transform
    // before we start the transition
    animated[0].offsetHeight

    animated.forEach(r => {
      r.style.transition = "transform 200ms ease-in-out, background-color 400ms ease-in-out"
      r.style.transform = ""
      r.style.backgroundColor = "var(--color-gray-100)"

      const onEnd = (e) => {
        if (e.propertyName !== "transform") return
        r.style.transition = ""
        r.style.backgroundColor = ""
        r.removeEventListener("transitionend", onEnd)
        pending--
        if (pending === 0) {
          this.animating = false
          if (this.pendingRefresh) return this.#refreshWithOverlay()
          if (afterAnimate) afterAnimate()
        }
      }
      r.addEventListener("transitionend", onEnd)
    })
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

  #moveToBottomOfPrioritized(row) {
    const children = this.#childrenOf(row)
    this.#animate([row, ...children], () => {
      this.prioritizedTarget.appendChild(row)
      children.forEach((r) => this.prioritizedTarget.appendChild(r))
      this.#persistOrder()
    })
  }

  #moveToUnprioritized(row) {
    const children = this.#childrenOf(row)
    const unprioritizedList = this.element.querySelector("[data-testid='unprioritized-list']")
    this.#animate([row, ...children], () => {
      const first = unprioritizedList.firstChild
      unprioritizedList.insertBefore(row, first)
      this.#insertChildrenAfter(row, children)
      this.#persistOrder()
    }, () => {
      this.#updateButtons(row, "unprioritized")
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

  #refreshWithOverlay() {
    this.pendingRefresh = false
    this.#showFlash("Syncing latest changes\u2026")
    this.#showOverlay()

    // Remove overlay after morph completes
    const cleanup = () => {
      this.#removeOverlay()
      document.removeEventListener("turbo:render", cleanup)
    }
    document.addEventListener("turbo:render", cleanup)

    Turbo.visit(window.location, { action: "replace" })
  }

  #showOverlay() {
    if (this.overlay) return
    this.overlay = document.createElement("div")
    this.overlay.id = "sortable-overlay"
    this.overlay.innerHTML = `
      <div class="flex items-center justify-center h-full">
        <svg class="animate-spin h-6 w-6 text-text-secondary" xmlns="http://www.w3.org/2000/svg" fill="none" viewBox="0 0 24 24">
          <circle class="opacity-25" cx="12" cy="12" r="10" stroke="currentColor" stroke-width="4"></circle>
          <path class="opacity-75" fill="currentColor" d="M4 12a8 8 0 018-8V0C5.373 0 0 5.373 0 12h4z"></path>
        </svg>
      </div>
    `
    Object.assign(this.overlay.style, {
      position: "absolute",
      inset: "0",
      zIndex: "30",
      backgroundColor: "oklch(0.97 0.003 260 / 0.7)",
      backdropFilter: "blur(1px)",
      borderRadius: "0.25rem"
    })
    this.element.style.position = "relative"
    this.element.appendChild(this.overlay)
  }

  #removeOverlay() {
    this.overlay?.remove()
    this.overlay = null
  }

  #cancelActiveDrag() {
    // SortableJS listens for pointerup/touchend to finalize — dispatch to cancel
    document.dispatchEvent(new PointerEvent("pointerup", { bubbles: true }))
    document.dispatchEvent(new Event("touchend", { bubbles: true }))
  }

  #showFlash(message) {
    const flash = document.createElement("div")
    flash.textContent = message
    flash.className = "fixed top-16 left-1/2 -translate-x-1/2 z-50 px-4 py-2 rounded bg-surface-header text-white text-sm shadow-lg transition-opacity duration-300"
    document.body.appendChild(flash)
    setTimeout(() => {
      flash.style.opacity = "0"
      setTimeout(() => flash.remove(), 300)
    }, 2000)
  }

  #updateButtons(row, section) {
    const container = row.querySelector("[data-drag-handle] .flex")
    if (!container) return

    const btnClass = "cursor-pointer rounded border border-transparent px-1 leading-none text-text-secondary hover:text-text-primary hover:border-border-muted"

    if (section === "prioritized") {
      container.innerHTML = `
        <span class="cursor-grab">⠿</span>
        <button data-action="click->sortable#moveUp" title="Move up" class="${btnClass}">↑</button>
        <button data-action="click->sortable#moveDown" title="Move down" class="${btnClass}">↓</button>
        <button data-quick-action data-action="click->sortable#demote" title="Remove from priorities" class="${btnClass}">×</button>
      `
    } else {
      container.innerHTML = `
        <button data-quick-action data-action="click->sortable#promote" title="Add to priorities" class="${btnClass}">+</button>
      `
    }
  }
}
