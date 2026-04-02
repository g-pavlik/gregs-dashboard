import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["display"]
  static values = { url: String }

  edit(event) {
    if (this.editing) return
    // Don't trigger edit when clicking links inside the title area
    if (event.target.closest("a")) return
    this.editing = true
    this.cancelled = false
    this.pendingRefresh = false

    const display = this.displayTarget
    this.originalText = display.textContent.trim()

    const input = document.createElement("input")
    input.type = "text"
    input.value = this.originalText
    input.className = "w-full rounded border border-border-muted bg-canvas-default px-1 py-0.5 text-sm font-medium text-text-primary focus:outline-none focus:border-accent-fg"
    input.dataset.action = "keydown->inline-edit#keydown blur->inline-edit#save"

    display.replaceWith(input)
    this.inputElement = input
    input.focus()
    input.select()

    this.editingRow = this.element.closest("tr")
    this.morphGuard = (event) => {
      if (this.editing && event.target === this.editingRow) {
        event.preventDefault()
        this.pendingRefresh = true
      }
    }
    document.addEventListener("turbo:before-morph-element", this.morphGuard)
  }

  keydown(event) {
    if (event.key === "Enter") {
      event.preventDefault()
      this.save()
    } else if (event.key === "Escape") {
      event.preventDefault()
      this.cancelled = true
      this.cancel()
    }
  }

  save() {
    if (!this.editing || this.cancelled) return
    const input = this.inputElement
    const newTitle = input.value.trim()

    if (newTitle === "" || newTitle === this.originalText) {
      this.cancel()
      return
    }

    this.replaceInputWithDisplay(newTitle)

    fetch(this.urlValue, {
      method: "PATCH",
      headers: {
        "Content-Type": "application/json",
        "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content
      },
      body: JSON.stringify({ title: newTitle })
    }).then(response => {
      if (!response.ok) {
        this.displayTarget.textContent = this.originalText
      }
    }).finally(() => {
      this.element.dataset.inlineEditSaved = ""
    })
  }

  cancel() {
    if (!this.editing) return
    this.replaceInputWithDisplay(this.originalText)
  }

  replaceInputWithDisplay(text) {
    this.editing = false
    const span = document.createElement("span")
    span.dataset.inlineEditTarget = "display"
    span.textContent = text

    this.inputElement.replaceWith(span)

    if (this.morphGuard) {
      document.removeEventListener("turbo:before-morph-element", this.morphGuard)
      this.morphGuard = null
    }
    if (this.pendingRefresh) {
      this.pendingRefresh = false
      Turbo.visit(window.location, { action: "replace" })
    }
  }
}
