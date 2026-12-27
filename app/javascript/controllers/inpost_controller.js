import { Controller } from '@hotwired/stimulus'

const origin = 'https://geowidget.inpost.pl'
let loading

function loadWidget() {
  if (customElements.get('inpost-geowidget')) return Promise.resolve()
  if (loading) return loading

  loading = new Promise((resolve, reject) => {
    const css = document.createElement('link')
    css.rel = 'stylesheet'
    css.href = origin + '/inpost-geowidget.css'
    const script = document.createElement('script')
    script.src = origin + '/inpost-geowidget.js'
    script.onload = resolve
    script.onerror = () => {
      script.remove()
      css.remove()
      loading = null
      reject()
    }
    document.head.append(css, script)
  })
  return loading
}

export default class extends Controller {
  static targets = ['locker', 'panel', 'point', 'address', 'preview', 'checkout', 'map', 'error']

  connect() {
    this.mapTarget.replaceChildren()
    this.toggle()
  }

  disconnect() {
    this.widget?.remove()
    this.widget = null
  }

  toggle() {
    const pickup = this.lockerTarget.checked
    this.panelTarget.hidden = !pickup
    this.pointTarget.disabled = this.addressTarget.disabled = !pickup
    this.checkoutTarget.disabled = pickup && !(this.pointTarget.value && this.addressTarget.value)
    if (pickup && !this.widget) this.showMap()
  }

  async showMap() {
    const map = this.mapTarget
    this.errorTarget.hidden = true
    try {
      await loadWidget()
    } catch {
      if (this.element.isConnected) this.errorTarget.hidden = false
      return
    }
    if (!map.isConnected || this.widget || !this.lockerTarget.checked) return

    const widget = document.createElement('inpost-geowidget')
    widget.setAttribute('token', map.dataset.token)
    widget.setAttribute('language', map.dataset.language)
    widget.setAttribute('config', 'parcelCollectInPost')
    widget.style.cssText = 'display:block;height: min(60vh, 500px)'
    widget.addEventListener('inpost.geowidget.init', ({ detail }) => {
      detail.api.addPointSelectedCallback(({ name, address }) => {
        if (this.widget !== widget || !this.lockerTarget.checked) return
        if (!name || !address?.line1 || !address.line2) {
          this.pointTarget.value = this.addressTarget.value = ''
          this.previewTarget.textContent = this.previewTarget.dataset.hint
          this.toggle()
          return
        }

        this.pointTarget.value = name
        this.addressTarget.value = [address.line1, address.line2].join(', ')
        this.previewTarget.textContent = 'InPost ' + name + ' · ' + this.addressTarget.value
        this.toggle()
      })
    }, { once: true })
    this.widget = widget
    map.append(widget)
  }
}
