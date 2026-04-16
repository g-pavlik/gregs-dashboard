import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  toggle(event) {
    const projectId = event.target.dataset.projectId
    const visible = event.target.checked

    fetch(`/projects/${projectId}/visibility`, {
      method: "PATCH",
      headers: {
        "Content-Type": "application/json",
        "X-CSRF-Token": document.querySelector("meta[name='csrf-token']").content
      },
      body: JSON.stringify({ visible })
    })
  }
}
