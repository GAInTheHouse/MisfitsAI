import { Controller } from "@hotwired/stimulus"

// After a failed submit replaces this fragment, center the invalid control and focus it.
// block "center" keeps the field off the viewport's top edge, which is what clips Name.
// preventScroll keeps focus from scrolling back to block-start.
export default class extends Controller {
  static targets = ["control"]

  connect() {
    if (!this.hasControlTarget) return

    this.controlTarget.scrollIntoView({ block: "center", inline: "nearest" })
    this.controlTarget.focus({ preventScroll: true })
  }
}
