import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["container", "template"]

  add() {
    const idx = this.containerTarget.children.length + 1
    const fragment = this.templateTarget.content.cloneNode(true)
    fragment.querySelectorAll("[name], [id], [for], [aria-label]").forEach((el) => {
      ["name", "id", "for", "aria-label"].forEach((attr) => {
        const value = el.getAttribute(attr)
        if (value && value.includes("__IDX__")) {
          el.setAttribute(attr, value.replace(/__IDX__/g, idx))
        }
      })
    })
    // Label copy uses the same token ("Color for custom item __IDX__").
    const textNodes = []
    const walker = document.createTreeWalker(fragment, NodeFilter.SHOW_TEXT)
    while (walker.nextNode()) textNodes.push(walker.currentNode)
    textNodes.forEach((node) => {
      if (node.nodeValue.includes("__IDX__")) {
        node.nodeValue = node.nodeValue.replace(/__IDX__/g, idx)
      }
    })
    this.containerTarget.appendChild(fragment)
  }

  remove(event) {
    event.preventDefault()
    event.target.closest("[data-shared--nested-rows-target='row']")?.remove()
  }
}
