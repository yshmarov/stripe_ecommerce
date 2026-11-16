import { Controller } from "@hotwired/stimulus"

// Delivery method picker with InPost parcel lockers.
//
// Uses the documented InPost Geowidget v5 integration
// (https://geowidget.inpost.pl/docs/): the <inpost-geowidget> element is
// rendered with onpoint="onpointselect", so the widget dispatches an
// "onpointselect" event on document whose event.detail is the selected
// PointInterface ({ name, address: { line1, line2 }, ... }).
export default class extends Controller {
  static targets = [
    "methodInput",
    "inpostPanel",
    "pointNameInput",
    "pointAddressInput",
    "preview",
    "previewText"
  ]

  static values = {
    pointEvent: { type: String, default: "onpointselect" }
  }

  connect() {
    this.handlePointSelected = (event) => this.selectPoint(event.detail)
    document.addEventListener(this.pointEventValue, this.handlePointSelected)
    this.toggle()
  }

  disconnect() {
    document.removeEventListener(this.pointEventValue, this.handlePointSelected)
  }

  toggle() {
    const inpostSelected = this.selectedMethod() === "inpost"

    if (this.hasInpostPanelTarget) {
      this.inpostPanelTarget.classList.toggle("hidden", !inpostSelected)
      this.inpostPanelTarget.querySelectorAll("input").forEach((input) => {
        input.disabled = !inpostSelected
        input.required = inpostSelected
      })
    }

    this.updatePreview()
  }

  selectPoint(point) {
    if (!point?.name) return

    const inpostInput = this.methodInputTargets.find((input) => input.value === "inpost")
    if (inpostInput) inpostInput.checked = true

    this.pointNameInputTarget.value = point.name
    this.pointAddressInputTarget.value = [point.address?.line1, point.address?.line2]
      .filter(Boolean)
      .join(", ")

    this.toggle()
  }

  updatePreview() {
    if (!this.hasPreviewTarget) return

    const summary = [this.pointNameInputTarget.value, this.pointAddressInputTarget.value]
      .map((value) => value.trim())
      .filter(Boolean)
      .join(" - ")

    this.previewTextTarget.textContent = summary
    this.previewTarget.classList.toggle("hidden", summary.length === 0)
  }

  selectedMethod() {
    return this.methodInputTargets.find((input) => input.checked)?.value
  }
}
