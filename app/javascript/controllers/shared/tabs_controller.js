import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["panel", "tab"]
  static values = { index: { type: Number, default: 0 } }

  select(event) {
    const tabs = this.ownTabs
    const paramIndex = event.params?.index
    const clickedTabIndex = tabs.indexOf(event.currentTarget)
    const index = paramIndex !== undefined ? Number(paramIndex) : clickedTabIndex
    if (Number.isNaN(index) || index < 0 || index >= tabs.length) return

    this.indexValue = index
    this.refresh()

    if (clickedTabIndex < 0 && tabs[index]) {
      tabs[index].scrollIntoView({ behavior: "smooth", block: "nearest", inline: "nearest" })
      tabs[index].focus({ preventScroll: true })
    }
  }

  indexValueChanged() {
    this.refresh()
  }

  refresh() {
    this.ownTabs.forEach((tab, i) => {
      tab.classList.toggle("active", i === this.indexValue)
      tab.setAttribute("aria-selected", i === this.indexValue ? "true" : "false")
    })
    this.ownPanels.forEach((panel, i) => {
      panel.hidden = i !== this.indexValue
    })

    const activeTab = this.ownTabs[this.indexValue]
    if (activeTab) {
      activeTab.scrollIntoView({ block: "nearest", inline: "nearest" })
    }
  }

  get ownTabs() {
    return this.tabTargets.filter((el) => el.closest('[data-controller~="shared--tabs"]') === this.element)
  }

  get ownPanels() {
    return this.panelTargets.filter((el) => el.closest('[data-controller~="shared--tabs"]') === this.element)
  }
}
