class CheckoutController < ApplicationController
  def create
    @order = @my_orders.find(params[:order_id])

    return redirect_to @order, notice: "Order must have at least one item" if @order.order_items.empty?
    return redirect_to @order, notice: "Order is not in draft status" unless @order.draft?

    @order.assign_delivery(params.permit(:delivery_method, :inpost_point, :inpost_address))
    if @order.inpost? && !Order.inpost_available?
      return redirect_to @order, alert: t("orders.delivery.unavailable")
    end
    return redirect_to @order, alert: t("orders.delivery.invalid") unless @order.valid?

    shipping = shipping_options
    return redirect_to @order, alert: t("orders.delivery.unavailable") unless shipping
    return redirect_to @order, alert: t("orders.delivery.invalid") unless @order.save

    # https://docs.stripe.com/api/checkout/sessions/object
    session = Stripe::Checkout::Session.create(
      locale: I18n.locale == :ua ? :ru : I18n.locale,
      allow_promotion_codes: Setting.allow_promotion_codes,
      phone_number_collection: { enabled: Setting.phone_number_collection },
      billing_address_collection: Setting.billing_address_collection,
      automatic_tax: { enabled: Setting.automatic_tax },
      **shipping,
      metadata: @order.delivery_metadata,
      customer_creation: "always",
      # consent_collection: {
      # terms_of_service: "required",
      # },
      # adaptive_pricing: {
      #   enabled: true
      # },
      currency: @order.currency,
      line_items:,
      mode: "payment",
      success_url: order_url(@order),
      cancel_url: order_url(@order),
      client_reference_id: @order.id
    )

    redirect_to session.url, allow_other_host: true, status: :see_other
  end

  private

  def line_items
    @order.order_items.map do |order_item|
      {
        price: order_item.price.stripe_price_id,
        quantity: order_item.quantity
      }
    end
  end

  def shipping_options
    locker_rate = ENV["INPOST_SHIPPING_RATE_ID"].presence
    if @order.inpost?
      return inpost_shipping(locker_rate)
    end

    return {} if Setting.shipping_countries.blank?

    # Exclude the pickup rate before applying Checkout's five-option limit.
    rates = Stripe::ShippingRate.list(limit: locker_rate ? 6 : 5, active: true)
    home_rates = rates.data.reject { |rate| rate.id == locker_rate }.first(5)
    {
      shipping_address_collection: { allowed_countries: Setting.shipping_countries },
      shipping_options: home_rates.map { |rate| { shipping_rate: rate.id } }
    }
  end

  def inpost_shipping(id)
    rate = Stripe::ShippingRate.retrieve(id)
    return unless rate.active && rate.fixed_amount.currency == @order.currency

    { shipping_options: [ { shipping_rate: rate.id } ] }
  rescue Stripe::InvalidRequestError
    nil
  end
end
