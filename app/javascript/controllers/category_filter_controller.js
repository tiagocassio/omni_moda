import { Controller } from "@hotwired/stimulus"

// Filters the storefront product grid using the circular category tabs.
export default class extends Controller {
  static targets = ["tab", "card"]

  connect() {
    const allTab = this.tabTargets.find((tab) => tab.dataset.category === "all") || this.tabTargets[0]
    if (allTab) this.select({ currentTarget: allTab })
  }

  select(event) {
    const category = event.currentTarget.dataset.category

    this.cardTargets.forEach((card) => {
      const matches = category === "all" || card.dataset.category === category
      card.classList.toggle("hidden", !matches)
    })

    this.tabTargets.forEach((tab) => {
      const active = tab === event.currentTarget
      tab.classList.toggle("opacity-60", !active)
      tab.setAttribute("aria-pressed", active.toString())

      const ring = tab.querySelector("[data-category-ring]")
      if (!ring) return
      ring.classList.toggle("ring-2", active)
      ring.classList.toggle("ring-primary", active)
      ring.classList.toggle("ring-offset-2", active)
      ring.classList.toggle("ring-offset-base-200", active)
    })
  }
}
