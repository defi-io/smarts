import { Controller } from "@hotwired/stimulus"

// Light / dark button in the nav: one click switches. The choice lives in a
// `theme` cookie shared by smarts.md and mcp.smarts.md; until the first click
// there is no cookie and the page uses the visitor's system setting.
// layouts/_theme_script applies it before first paint: pages are publicly
// cached, so the server never renders a per-visitor theme.
export default class extends Controller {
  toggle() {
    const root = document.documentElement
    const system = matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light"
    const theme = (root.dataset.theme || system) === "dark" ? "light" : "dark"
    const domain = /(^|\.)smarts\.md$/.test(location.hostname) ? ";domain=smarts.md" : ""

    document.cookie = `theme=${theme};path=/;max-age=${365 * 24 * 60 * 60};SameSite=Lax${domain}`
    root.dataset.theme = theme
  }
}
