import { Controller } from "@hotwired/stimulus"

// Product drawer: opens the modal, keeps price/stock/SKU in sync with the
// selected variant and updates the WhatsApp/Instagram CTAs with the SKU.
export default class extends Controller {
  static targets = [
    "dialog", "price", "stock", "sku", "whatsapp", "instagram", "copyPrefix", "checkoutVariant"
  ]

  connect() {
    this.preventDisabledNavigation = (event) => {
      if (event.currentTarget.getAttribute("aria-disabled") === "true") event.preventDefault()
    }
    if (this.hasWhatsappTarget) this.whatsappTarget.addEventListener("click", this.preventDisabledNavigation)
    if (this.hasInstagramTarget) this.instagramTarget.addEventListener("click", this.preventDisabledNavigation)

    this.updateFromSelected()
  }

  open(event) {
    event.preventDefault()
    this.dialogTarget.showModal()
  }

  close(event) {
    event.preventDefault()
    this.dialogTarget.close()
  }

  backdropClose(event) {
    if (event.target === this.dialogTarget) this.dialogTarget.close()
  }

  selectVariant() {
    this.updateFromSelected()
  }

  async copySku(event) {
    event.preventDefault()
    const option = this.selectedOption()
    if (!option || !this.hasCopyPrefixTarget) return

    try {
      await navigator.clipboard.writeText(option.dataset.sku)
      this.flashCopyLabel()
    } catch (error) {
      console.warn("Clipboard unavailable", error)
    }
  }

  selectedOption() {
    return this.element.querySelector("input[data-product-drawer-target='option']:checked")
  }

  updateFromSelected() {
    const option = this.selectedOption()
    if (!option) return

    const inStock = option.dataset.inStock === "true"

    if (this.hasPriceTarget) this.priceTarget.textContent = option.dataset.price
    if (this.hasSkuTarget) this.skuTarget.textContent = option.dataset.sku
    this.element.querySelectorAll("[data-product-drawer-target='checkoutVariant']").forEach((input) => {
      input.value = option.value
    })

    if (this.hasStockTarget) {
      this.stockTarget.textContent = inStock ? option.dataset.stockAvailableLabel : option.dataset.stockSoldOutLabel
      this.stockTarget.classList.toggle("badge-success", inStock)
      this.stockTarget.classList.toggle("badge-error", !inStock)
    }

    this.syncCta(this.whatsappTarget, option.dataset.whatsappUrl, inStock, this.hasWhatsappTarget)
    this.syncCta(this.instagramTarget, option.dataset.instagramUrl, inStock, this.hasInstagramTarget)
  }

  syncCta(link, url, inStock, present) {
    if (!present) return

    const enabled = inStock && Boolean(url)
    link.href = enabled ? url : "#"
    link.classList.toggle("btn-disabled", !enabled)
    link.setAttribute("aria-disabled", (!enabled).toString())
  }

  flashCopyLabel() {
    if (!this.hasCopyPrefixTarget) return
    const prefix = this.copyPrefixTarget.dataset.prefix
    const copied = this.copyPrefixTarget.dataset.copied

    this.copyPrefixTarget.textContent = copied
    clearTimeout(this.copyTimeout)
    this.copyTimeout = setTimeout(() => {
      this.copyPrefixTarget.textContent = prefix
    }, 1500)
  }
}
