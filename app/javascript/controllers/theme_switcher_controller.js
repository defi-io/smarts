import { Controller } from "@hotwired/stimulus"

// Light / dark / follow-the-system menu in the nav. The choice lives in a
// `theme` cookie shared by smarts.md and mcp.smarts.md; no cookie means "follow
// the system". layouts/_theme_script applies it before first paint: pages are
// publicly cached, so the server never renders a per-visitor theme.
export default class extends Controller {
  static targets = ["menu", "option", "button"]

  connect() {
    this.render()
  }

  toggle() {
    this.setOpen(this.menuTarget.classList.contains("hidden"))
  }

  close(event) {
    if (event.type === "click" && this.element.contains(event.target)) return
    this.setOpen(false)
  }

  select(event) {
    const theme = event.currentTarget.dataset.themeChoice
    const domain = /(^|\.)smarts\.md$/.test(location.hostname) ? ";domain=smarts.md" : ""
    const maxAge = theme === "system" ? 0 : 365 * 24 * 60 * 60
    document.cookie = `theme=${theme};path=/;max-age=${maxAge};SameSite=Lax${domain}`

    if (theme === "system") {
      delete document.documentElement.dataset.theme
    } else {
      document.documentElement.dataset.theme = theme
    }
    this.render()
    this.setOpen(false)
  }

  setOpen(open) {
    this.menuTarget.classList.toggle("hidden", !open)
    this.buttonTarget.setAttribute("aria-expanded", open)
  }

  render() {
    const current = document.documentElement.dataset.theme || "system"
    this.optionTargets.forEach((option) => {
      option.setAttribute("aria-pressed", option.dataset.themeChoice === current)
    })
  }
}
