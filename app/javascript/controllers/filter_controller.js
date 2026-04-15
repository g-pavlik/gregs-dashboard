import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { url: String }

  toggle() {
    const unchecked = [...this.element.querySelectorAll("input[type=checkbox]:not(:checked)")]
      .map(cb => cb.value)
    const url = new URL(this.urlValue, window.location.origin)
    if (unchecked.length) {
      url.searchParams.set("hide", unchecked.join(","))
    }
    this.element.closest("turbo-frame").src = url.toString()
  }
}
