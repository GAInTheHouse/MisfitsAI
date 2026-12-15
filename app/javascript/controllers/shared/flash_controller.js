import { Controller } from "@hotwired/stimulus"

// A live region already in the first HTML of a visit is usually silent.
// Focusing the banner is what gets it announced. A stream update does not
// reconnect this controller; an inserted alert connects its target instead,
// and a notice-only stream leaves focus where it is.
export default class extends Controller {
  static targets = ["alert"]

  connect() {
    this.focusMessage()
  }

  alertTargetConnected() {
    this.focusMessage()
  }

  focusMessage() {
    requestAnimationFrame(() => {
      const message = this.element.querySelector("[role='alert']") || this.element.querySelector("[role='status']")
      message?.focus()
    })
  }
}
