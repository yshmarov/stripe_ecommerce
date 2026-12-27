require "application_system_test_case"

class InpostDeliveryTest < ApplicationSystemTestCase
  setup do
    @token = ENV["INPOST_GEOWIDGET_TOKEN"]
    @rate = ENV["INPOST_SHIPPING_RATE_ID"]
    ENV["INPOST_GEOWIDGET_TOKEN"] = "fixture"
    ENV["INPOST_SHIPPING_RATE_ID"] = "shr_pickup"
    Setting.stubs(:default_currency).returns("usd")
    Setting.stubs(:shipping_countries).returns([ "PL" ])
    Stripe::File.stubs(:retrieve).returns(Stripe::File.construct_from(links: [ { url: nil } ]))
    Stripe::Price.stubs(:retrieve).returns(Stripe::Price.construct_from(active: true, product: { active: true }))
    Stripe::ShippingRate.stubs(:retrieve).returns(Stripe::ShippingRate.construct_from(
      id: "shr_pickup", active: true, fixed_amount: { currency: "usd" }
    ))
  end

  teardown do
    ENV["INPOST_GEOWIDGET_TOKEN"] = @token
    ENV["INPOST_SHIPPING_RATE_ID"] = @rate
  end

  test "choosing another locker submits the visible choice in one checkout" do
    product = products(:monster_classic)
    visit products_path
    find("form[action='#{add_to_cart_path(prices(:one))}'] button").click
    assert_text I18n.t("shop.add_to_cart.added_to_cart", product: product.name)
    order = Order.last
    visit order_path(order)
    assert_checked_field I18n.t("orders.delivery.home")

    # Exercise real Stimulus targets and form submission without a live map token.
    page.execute_script(<<~JS)
      customElements.define("inpost-geowidget", class extends HTMLElement {
        connectedCallback() {
          const api = { addPointSelectedCallback: callback => { this.pick = callback } }
          this.dispatchEvent(new CustomEvent("inpost.geowidget.init", { detail: { api } }))
        }
      })
    JS
    choose I18n.t("orders.delivery.locker")
    assert_selector "inpost-geowidget[config=parcelCollectInPost]"
    assert_selector "button[data-inpost-target=checkout]:disabled"
    select_point("KRA012")
    assert_text "InPost KRA012"
    choose I18n.t("orders.delivery.home")
    select_point("LATE01")
    choose I18n.t("orders.delivery.locker")
    assert_text "InPost KRA012"
    page.execute_script('document.querySelector("inpost-geowidget").pick({ name: "INCOMPLETE" })')
    assert_text I18n.t("orders.delivery.hint")
    assert_selector "button[data-inpost-target=checkout]:disabled"
    select_point("WAW94A")
    assert_text "InPost WAW94A"

    Stripe::Checkout::Session.stubs(:create).returns(Stripe::Checkout::Session.construct_from(url: orders_path))
    find("button[data-inpost-target=checkout]").click
    assert_current_path orders_path
    assert_equal "WAW94A", order.reload.inpost_point
    assert_equal "Testowa 1, Warszawa", order.inpost_address
  end

  private

  def select_point(name)
    page.execute_script(<<~JS, name)
      document.querySelector("inpost-geowidget").pick({
        name: arguments[0], address: { line1: "Testowa 1", line2: "Warszawa" }
      })
    JS
  end
end
