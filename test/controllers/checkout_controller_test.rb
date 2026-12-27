require "test_helper"

class CheckoutControllerTest < ActionDispatch::IntegrationTest
  PICKUP = { delivery_method: "inpost", inpost_point: "KRA012", inpost_address: "Testowa 1, Kraków" }.freeze
  URL = "https://checkout.example.test/complete"

  setup do
    @environment = ENV.to_h.slice("INPOST_GEOWIDGET_TOKEN", "INPOST_SHIPPING_RATE_ID", "STRIPE_WEBHOOK_SECRET")
    ENV.update("INPOST_GEOWIDGET_TOKEN" => "test-map", "INPOST_SHIPPING_RATE_ID" => "shr_locker", "STRIPE_WEBHOOK_SECRET" => "test-only")
    Setting.stubs(:default_currency).returns("usd")
    Setting.stubs(:shipping_countries).returns(%w[PL FR])
    Stripe::File.stubs(:retrieve).returns(Stripe::File.construct_from(links: [ { url: nil } ]))
    Stripe::Price.stubs(:retrieve).returns(Stripe::Price.construct_from(active: true, product: { active: true }))
    post add_to_cart_path(prices(:one))
    @order = Order.last
    @path = order_checkout_index_path(@order)
  end

  teardown do
    %w[INPOST_GEOWIDGET_TOKEN INPOST_SHIPPING_RATE_ID STRIPE_WEBHOOK_SECRET].each { |key| ENV[key] = @environment[key] }
  end

  test "only the draft page offers pickup and home is the default" do
    get orders_path
    assert_select "a[href=?]", order_path(@order), text: I18n.t("orders.delivery.choose")
    assert_select "input[name=delivery_method]", count: 0
    get order_path(@order)
    assert_select "input[name=delivery_method][value=home_delivery][checked]"
    assert_select "input[name=delivery_method][value=inpost]"
    assert_select "form[action=?] button", @path, text: /5[.,]99/
    assert_select "script[src*='geowidget']", count: 0
  end

  test "sends this submission's locker and its rate without asking for a street address" do
    @order.update!(PICKUP.merge(inpost_point: "OLD01"))
    Stripe::ShippingRate.expects(:retrieve).with("shr_locker").returns(rate)
    Stripe::ShippingRate.expects(:list).never
    expect_session do |options|
      assert_equal [ { shipping_rate: "shr_locker" } ], options[:shipping_options]
      assert_not options.key?(:shipping_address_collection)
      assert_equal PICKUP.stringify_keys, options[:metadata]
    end
    post @path, params: PICKUP
    assert_redirected_to URL
    assert_equal PICKUP.stringify_keys, @order.reload.delivery_metadata
    get order_path(@order)
    assert_select "input[name=delivery_method][value=inpost][checked]"
    assert_select "p[role=status]", text: /KRA012/
  end

  test "home clears stale locker fields and excludes the locker rate before taking five" do
    @order.update!(PICKUP)
    rates = [ rate ] + (1..5).map { |i| rate(id: "shr_home_#{i}") }
    Stripe::ShippingRate.expects(:list).with(limit: 6, active: true).returns(Struct.new(:data).new(rates))
    expect_session do |options|
      assert_equal %w[PL FR], options.dig(:shipping_address_collection, :allowed_countries)
      assert_equal rates.drop(1).map(&:id), options[:shipping_options].pluck(:shipping_rate)
      assert_equal({ "delivery_method" => "home_delivery" }, options[:metadata])
    end
    post @path, params: PICKUP.merge(delivery_method: "home_delivery")
    assert_redirected_to URL
    assert_nil @order.reload.inpost_point
    assert_nil @order.inpost_address
  end

  test "invalid or unconfigured choices never start checkout" do
    Stripe::Checkout::Session.expects(:create).never
    Stripe::ShippingRate.expects(:retrieve).never
    [ { delivery_method: "inpost" }, { delivery_method: "other" }, PICKUP.merge(inpost_point: "bad code") ].each do |selection|
      post @path, params: selection
      assert_redirected_to @order
      assert_equal I18n.t("orders.delivery.invalid"), flash[:alert]
    end
    ENV.delete("INPOST_GEOWIDGET_TOKEN")
    get order_path(@order)
    assert_select "input[value=inpost]", count: 0
    post @path, params: PICKUP
    assert_redirected_to @order
    assert_equal I18n.t("orders.delivery.unavailable"), flash[:alert]
    assert_equal "home_delivery", @order.reload.delivery_method
  end

  test "missing delivery method does not overwrite a saved point" do
    @order.update!(PICKUP)
    Stripe::Checkout::Session.expects(:create).never
    post @path
    assert_redirected_to @order
    assert_equal PICKUP.stringify_keys, @order.reload.delivery_metadata
  end

  test "a store without shipping still checks out without rate lookup" do
    Setting.stubs(:shipping_countries).returns([])
    Stripe::ShippingRate.expects(:list).never
    get order_path(@order)
    assert_select "input[type=hidden][name=delivery_method][value=home_delivery]"
    assert_select "input[value=inpost]", count: 0
    expect_session do |options|
      assert_not options.key?(:shipping_options)
      assert_not options.key?(:shipping_address_collection)
    end
    post @path, params: { delivery_method: "home_delivery" }
    assert_redirected_to URL
  end

  test "disabled or wrong-currency pickup never falls through to free shipping" do
    Stripe::Checkout::Session.expects(:create).never
    Stripe::ShippingRate.expects(:retrieve).twice.returns(rate(active: false), rate(currency: "eur"))
    2.times do
      post @path, params: PICKUP
      assert_redirected_to @order
      assert_equal I18n.t("orders.delivery.unavailable"), flash[:alert]
    end
    assert_nil @order.reload.inpost_point
  end

  test "paid session restores its own locker after a later edit in another tab" do
    session = {
      id: "cs_test", client_reference_id: @order.id.to_s, payment_status: "paid",
      metadata: PICKUP, created: 1_750_000_000, amount_total: 599, amount_subtotal: 599,
      total_details: { amount_shipping: 0, amount_tax: 0, amount_discount: 0 },
      customer_details: { name: "Test", email: "test@example.com", phone: nil }
    }
    Stripe::Webhook.stubs(:construct_event).returns(Stripe::Event.construct_from(
      type: "checkout.session.completed", data: { object: session.merge(object: "checkout.session") }
    ))
    Stripe::Checkout::Session.stubs(:list_line_items).returns(Stripe::ListObject.construct_from(
      data: [ { price: { id: prices(:one).stripe_price_id, unit_amount: 599 }, quantity: 1, amount_total: 599 } ]
    ))
    Notifications::OrderCreatedJob.expects(:perform_later)
    post webhooks_path
    assert_response :success
    assert @order.reload.submitted?
    assert_equal PICKUP.stringify_keys, @order.delivery_metadata
    get order_path(@order)
    assert_select "p", text: /KRA012/, count: 1
    Telegrama.expects(:send_message).with { |message, **| message.include?("InPost KRA012") }
    Notifications::OrderCreatedJob.perform_now(@order)
  end

  private

  def rate(id: "shr_locker", active: true, currency: "usd")
    Stripe::ShippingRate.construct_from(id:, active:, fixed_amount: { currency:, amount: 500 })
  end

  def expect_session
    Stripe::Checkout::Session.expects(:create).with { |options| yield(options); true }
      .returns(Stripe::Checkout::Session.construct_from(url: URL))
  end
end
