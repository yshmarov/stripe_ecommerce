class AddDeliveryToOrders < ActiveRecord::Migration[8.0]
  def change
    add_column :orders, :delivery_method, :string, null: false, default: "home_delivery"
    add_column :orders, :inpost_point, :string
    add_column :orders, :inpost_address, :string
  end
end
