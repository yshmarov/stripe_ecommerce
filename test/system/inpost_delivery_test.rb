require "application_system_test_case"
require "ostruct"

class InpostDeliveryTest < ApplicationSystemTestCase
  setup do
    # The first request in a fresh test process can be slow (asset compilation).
    @previous_max_wait_time = Capybara.default_max_wait_time
    Capybara.default_max_wait_time = 10
    @account = accounts(:one)
    @price = create_sellable_price
    Stripe::Price.stubs(:retrieve).returns(OpenStruct.new(active: true, product: OpenStruct.new(active: true)))
  end

  teardown do
    Capybara.default_max_wait_time = @previous_max_wait_time
  end

  test "picking an InPost locker on the map saves it on the order" do
    order = add_item_to_cart

    visit order_path(order)
    assert_button "Complete order", disabled: true

    choose "InPost"
    assert_field "order_delivery_details_point_name", disabled: false

    # Same event the Geowidget dispatches for onpoint="onpointselect":
    # event.detail is the selected PointInterface.
    page.execute_script(<<~JS)
      document.dispatchEvent(new CustomEvent("onpointselect", {
        detail: { name: "KRA01M", address: { line1: "Pawia 5", line2: "31-154 Kraków" } }
      }))
    JS

    assert_field "order_delivery_details_point_name", with: "KRA01M"
    assert_field "order_delivery_details_point_address", with: "Pawia 5, 31-154 Kraków"
    assert_text "KRA01M - Pawia 5, 31-154 Kraków"

    click_on "Save delivery method"

    assert_saved_delivery "InPost: KRA01M - Pawia 5, 31-154 Kraków"
    assert_button "Complete order", disabled: false

    order.reload
    assert_equal "inpost", order.delivery_method
    assert_equal({ "point_name" => "KRA01M", "point_address" => "Pawia 5, 31-154 Kraków" }, order.delivery_details)
  end

  test "typing locker details manually also saves them" do
    order = add_item_to_cart

    visit order_path(order)
    choose "InPost"
    fill_in "order_delivery_details_point_name", with: "WAW01A"
    fill_in "order_delivery_details_point_address", with: "Stawki 2, 00-193 Warszawa"
    click_on "Save delivery method"

    assert_saved_delivery "InPost: WAW01A - Stawki 2, 00-193 Warszawa"
    order.reload
    assert_equal "inpost", order.delivery_method
    assert_equal({ "point_name" => "WAW01A", "point_address" => "Stawki 2, 00-193 Warszawa" }, order.delivery_details)
  end

  test "home delivery hides and does not submit locker fields" do
    order = add_item_to_cart

    visit order_path(order)
    choose "InPost"
    fill_in "order_delivery_details_point_name", with: "WAW01A"
    choose "Home delivery"
    assert_no_field "order_delivery_details_point_name"
    click_on "Save delivery method"

    assert_saved_delivery "Home delivery"
    order.reload
    assert_equal "home_delivery", order.delivery_method
    assert_equal({}, order.delivery_details)
  end

  private

  def assert_saved_delivery(summary)
    assert_text "Delivery method: #{summary}"
  end

  def add_item_to_cart
    visit products_path
    card = "##{ActionView::RecordIdentifier.dom_id(@price.product)}"
    find(card).click_on "Add to cart"
    assert_selector "#{card} .du-badge", text: "1"
    Order.order(:created_at).last
  end

  def create_sellable_price
    product = Product.unscoped.create!(
      account: @account,
      name: "Test Coffee",
      stripe_product_id: "prod_system_#{SecureRandom.hex(4)}",
      stripe_product: { id: "prod_system", name: "Test Coffee", active: true, images: [] }
    )

    product.prices.create!(
      stripe_price_id: "price_system_#{SecureRandom.hex(4)}",
      stripe_price: { id: "price_system", unit_amount: 2500, currency: "pln", active: true, type: "one_time" }
    )
  end
end
