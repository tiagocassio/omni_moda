import { Controller } from "@hotwired/stimulus"

// Keeps the daisyUI countdown aligned with the Pix expiration timestamp and
// replaces the status line once the payment window closes.
export default class extends Controller {
  static targets = ["minutes", "seconds", "status"]
  static values = { expiresAt: String, expiredText: String }

  connect() {
    this.tick = this.tick.bind(this)
    this.render()
    this.timer = setInterval(this.tick, 1000)
  }

  disconnect() {
    clearInterval(this.timer)
  }

  tick() {
    this.render()
  }

  render() {
    const expiresAt = Date.parse(this.expiresAtValue)
    if (Number.isNaN(expiresAt)) return

    const remaining = Math.max(0, Math.floor((expiresAt - Date.now()) / 1000))
    const minutes = Math.floor(remaining / 60)
    const seconds = remaining % 60

    this.setCountdown(this.hasMinutesTarget ? this.minutesTarget : null, minutes)
    this.setCountdown(this.hasSecondsTarget ? this.secondsTarget : null, seconds)

    if (remaining === 0 && this.hasStatusTarget && this.statusTarget.dataset.expiredState !== "true") {
      this.statusTarget.dataset.expiredState = "true"
      this.statusTarget.textContent = this.expiredTextValue
      this.statusTarget.classList.add("text-error")
    }
  }

  setCountdown(target, value) {
    if (!target) return

    const padded = String(value).padStart(2, "0")
    target.style.setProperty("--value", String(value))
    target.textContent = padded
    target.setAttribute("aria-label", padded)
  }
}
