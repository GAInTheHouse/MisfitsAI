import { Controller } from "@hotwired/stimulus"

// Issue #57: switches the body measurement inputs between metric and US/imperial. Values typed but not saved are
// converted, so they are not read in the wrong unit. The inactive group is hidden and disabled, so only the chosen
// system is submitted; the server converts it to cm/kg (Profiles::MeasurementForm).
const CM_PER_INCH = 2.54
const KG_PER_POUND = 0.45359237
const BODY = ["chest", "waist", "hips", "inseam"]

export default class extends Controller {
  static targets = ["group"]

  connect() {
    this.initialSystem = this.checkedSystem()
  }

  switch(event) {
    if (event.target.value === "imperial") this.toImperial()
    else this.toMetric()
    this.show(event.target.value)
  }

  // Discard (form.reset()) restores the saved values and the saved system. The reset event fires before the reset,
  // so show the saved system's inputs now; the dirty-form check that follows then compares the right fields.
  reset() {
    this.show(this.initialSystem)
  }

  toImperial() {
    const cm = this.read("height_cm")
    if (cm === null) {
      this.write("height_ft", null)
      this.write("height_in", null)
    } else {
      const total = Math.round((cm / CM_PER_INCH) * 10) / 10
      const feet = Math.floor(total / 12)
      this.write("height_ft", feet)
      this.write("height_in", total - feet * 12)
    }
    this.write("weight_lb", this.scale(this.read("weight_kg"), 1 / KG_PER_POUND))
    BODY.forEach((f) => this.write(`${f}_in`, this.scale(this.read(`${f}_cm`), 1 / CM_PER_INCH)))
  }

  toMetric() {
    const feet = this.read("height_ft")
    const inches = this.read("height_in")
    const height = feet === null && inches === null ? null : ((feet || 0) * 12 + (inches || 0)) * CM_PER_INCH
    this.write("height_cm", height)
    this.write("weight_kg", this.scale(this.read("weight_lb"), KG_PER_POUND))
    BODY.forEach((f) => this.write(`${f}_cm`, this.scale(this.read(`${f}_in`), CM_PER_INCH)))
  }

  show(system) {
    this.groupTargets.forEach((group) => {
      const active = group.dataset.system === system
      group.hidden = !active
      group.querySelectorAll("input").forEach((input) => { input.disabled = !active })
    })
  }

  checkedSystem() {
    return this.element.querySelector("input[name='body_measurement[measurement_system]']:checked")?.value || "metric"
  }

  scale(value, factor) {
    return value === null ? null : value * factor
  }

  read(name) {
    const raw = this.field(name)?.value.trim()
    if (!raw) return null
    const value = Number(raw)
    return Number.isFinite(value) ? value : null
  }

  write(name, value) {
    const input = this.field(name)
    if (input) input.value = value === null ? "" : String(Math.round(value * 10) / 10)
  }

  field(name) {
    return this.element.querySelector(`[data-unit-field='${name}']`)
  }
}
