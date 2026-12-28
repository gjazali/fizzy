import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static values = { label: String }
  static targets = [ "referrerBackLink" ]

  rememberLocation(event) {
    if (event?.detail?.url && this.#isSamePage(event.detail.url)) { return }

    sessionStorage.setItem("referrerUrl", window.location.href)
    sessionStorage.setItem("referrerLabel", this.labelValue)
  }

  backIfSamePath(event) {
    if (event.ctrlKey || event.metaKey || event.shiftKey) { return }

    const link = event.target.closest("a")
    const targetUrl = new URL(link.href)

    if (this.#referrerPath && targetUrl.pathname === this.#referrerPath) {
      event.preventDefault()
      Turbo.visit(this.#referrerUrl)
    }
  }

  referrerBackLinkTargetConnected(link) {
    this.#applyReferrer(link)
  }

  refreshReferrerBackLinks() {
    this.referrerBackLinkTargets.forEach(link => this.#applyReferrer(link))
  }

  #applyReferrer(link) {
    if (!this.#referrerUrl || !this.#referrerLabel) { return }

    const allowedPaths = (link.dataset.turboNavigationAllowedReferrerPaths || "").split(",").map(path => this.#stripTrailingSlash(path))
    const referrerPath = this.#stripTrailingSlash(new URL(this.#referrerUrl).pathname)
    if (!allowedPaths.includes(referrerPath)) { return }

    link.href = this.#referrerUrl
    const strong = link.querySelector("strong")
    if (strong) { strong.textContent = `Back to ${this.#referrerLabel}` }
  }

  #isSamePage(url) {
    const current = new URL(window.location.href)
    const target = new URL(url, window.location.href)
    return target.origin === current.origin &&
      this.#stripTrailingSlash(target.pathname) === this.#stripTrailingSlash(current.pathname) &&
      target.search === current.search
  }

  #stripTrailingSlash(path) {
    return path.replace(/\/$/, "")
  }

  get #referrerPath() {
    if (!this.#referrerUrl) return null
    return new URL(this.#referrerUrl).pathname
  }

  get #referrerUrl() {
    return sessionStorage.getItem("referrerUrl")
  }

  get #referrerLabel() {
    return sessionStorage.getItem("referrerLabel")
  }
}
