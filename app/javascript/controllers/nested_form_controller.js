import { Controller } from "@hotwired/stimulus"

// Adds and removes product variant rows in the admin product form.
export default class extends Controller {
  static targets = ["container", "template"]

  add(event) {
    event.preventDefault()
    const template = this.templateTarget.content.firstElementChild
    if (!template) return
    const html = template.outerHTML.replaceAll("NEW_RECORD", Date.now().toString())
    this.containerTarget.insertAdjacentHTML("beforeend", html)
  }

  remove(event) {
    event.preventDefault()
    const row = event.target.closest("[data-nested-form-target='row']")
    if (!row) return

    if (row.dataset.persisted === "true") {
      const destroyField = row.querySelector("input[name$='[_destroy]']")
      if (destroyField) destroyField.value = "1"
      row.classList.add("hidden")
    } else {
      row.remove()
    }
  }
}
