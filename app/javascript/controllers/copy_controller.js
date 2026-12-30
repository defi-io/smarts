import { Controller } from "@hotwired/stimulus"

// Copies the `text` value to the clipboard when the element is clicked.
// Usage:
//   <button data-controller="copy"
//           data-copy-text-value="hello"
//           data-action="click->copy#write">Copy</button>
// The button text confirms in the page's language (<html lang>).
const LABELS = {
  en: { copied: "Copied", failed: "Failed" },
  "zh-CN": { copied: "已复制", failed: "复制失败" },
  "zh-TW": { copied: "已複製", failed: "複製失敗" }
}

export default class extends Controller {
  static values = { text: String }

  async write(event) {
    const button = event.currentTarget
    const labels = LABELS[document.documentElement.lang] || LABELS.en
    this.original ||= button.textContent // a second click must not save "Copied" as the original
    let label = labels.copied
    try {
      await navigator.clipboard.writeText(this.textValue)
    } catch (err) {
      console.error("[copy] clipboard write failed", err)
      label = labels.failed
    }
    button.textContent = label
    clearTimeout(this.timer)
    this.timer = setTimeout(() => { button.textContent = this.original }, 1500)
  }
}
