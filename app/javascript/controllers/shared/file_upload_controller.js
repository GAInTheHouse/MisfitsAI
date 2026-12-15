import { Controller } from "@hotwired/stimulus"

// Shows that a photo form is transferring. Frame forms report bytes sent. Full-page forms, which
// rely on a flash notice after redirect, keep a normal submit and only show a message.
export default class extends Controller {
  static targets = ["status", "bar", "submit"]
  static values = { mode: { type: String, default: "xhr" } }

  submit(event) {
    if (this.modeValue === "message") {
      this.showMessage("Uploading photos…")
      // Disable after the browser has accepted the submit. Doing it now can cancel the navigation.
      setTimeout(() => this.disableSubmit(), 0)
      return
    }

    event.preventDefault()
    const body = new FormData(this.element)
    this.disableSubmit()
    this.showMessage("Uploading… 0%", 0)
    this.post(body)
  }

  post(body) {
    const form = this.element
    const xhr = new XMLHttpRequest()
    xhr.open((form.getAttribute("method") || "post").toUpperCase(), form.action)
    const token = document.querySelector("meta[name='csrf-token']")?.getAttribute("content")
    if (token) xhr.setRequestHeader("X-CSRF-Token", token)
    xhr.setRequestHeader("Accept", "text/html, application/xhtml+xml")
    const frame = form.closest("turbo-frame")
    if (frame?.id) xhr.setRequestHeader("Turbo-Frame", frame.id)

    xhr.upload.addEventListener("progress", (progress) => {
      if (!progress.lengthComputable || progress.total === 0) {
        this.showMessage("Uploading…")
        return
      }
      const pct = Math.min(100, Math.round((progress.loaded / progress.total) * 100))
      const loaded = this.megabytes(progress.loaded)
      const total = this.megabytes(progress.total)
      this.showMessage(`Uploading… ${pct}% (${loaded} MB of ${total} MB)`, pct)
    })

    xhr.addEventListener("load", () => this.applyResponse(xhr))
    xhr.addEventListener("error", () => this.fail())
    xhr.addEventListener("abort", () => this.fail())
    xhr.send(body)
  }

  applyResponse(xhr) {
    const frame = this.element.closest("turbo-frame")
    if (frame && xhr.status >= 200 && xhr.status < 500) {
      const next = this.frameElement(xhr.responseText, frame.id)
      if (next) {
        frame.replaceWith(document.adoptNode(next))
        return
      }
    }
    this.fail()
  }

  frameElement(html, id) {
    const parsed = new DOMParser().parseFromString(html, "text/html")
    return parsed.querySelector(`turbo-frame#${CSS.escape(id)}`)
  }

  showMessage(text, percent = null) {
    if (!this.hasStatusTarget) return
    this.statusTarget.hidden = false
    this.statusTarget.textContent = text
    if (!this.hasBarTarget) return
    this.barTarget.hidden = false
    if (percent == null) this.barTarget.removeAttribute("value")
    else this.barTarget.value = percent
  }

  disableSubmit() {
    this.submitTargets.forEach((button) => {
      button.disabled = true
      button.setAttribute("aria-disabled", "true")
    })
  }

  fail() {
    this.showMessage("Upload failed. Please try again.")
    this.submitTargets.forEach((button) => {
      button.disabled = false
      button.removeAttribute("aria-disabled")
    })
  }

  megabytes(bytes) {
    const mb = bytes / (1024 * 1024)
    return mb >= 10 ? String(Math.round(mb)) : mb.toFixed(1)
  }
}
