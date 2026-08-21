import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { repo: String }

  connect() {
    this.#updateHref()
    this.#scheduleNextUpdate()
  }

  disconnect() {
    clearTimeout(this.timer)
  }

  #updateHref() {
    const since = new Date(Date.now() - 7 * 86400000).toISOString().slice(0, 10)
    this.element.href = `https://github.com/${this.repoValue}/pulls?q=is%3Apr+is%3Amerged+assignee%3A%40me+merged%3A%3E%3D${since}+sort%3Aupdated-desc`
  }

  #scheduleNextUpdate() {
    const now = new Date()
    const tomorrow = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1)
    const msUntilMidnight = tomorrow - now + 1000 // +1s buffer

    this.timer = setTimeout(() => {
      this.#updateHref()
      this.#scheduleNextUpdate()
    }, msUntilMidnight)
  }
}
